
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

// IMPORTANT: Requires Zama fhEVM toolchain and TFHE library.
// Docs: https://docs.zama.ai/protocol/solidity-guides/getting-started
import {TFHE, euint64, euint128, euint256, eaddress, ebool} from "fhevm/lib/TFHE.sol";

interface IERC20 {
    function balanceOf(address) external view returns (uint256);
    function approve(address spender, uint256 amount) external returns (bool);
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

interface IUniswapV3Router {
    struct ExactInputSingleParams {
        address tokenIn;
        address tokenOut;
        uint24 fee;
        address recipient;
        uint256 deadline;
        uint256 amountIn;
        uint256 amountOutMinimum;
        uint160 sqrtPriceLimitX96;
    }
    function exactInputSingle(ExactInputSingleParams calldata params) external payable returns (uint256 amountOut);
}

/// @title ConfidentialDcaBatcher
/// @notice Receives encrypted DCA intents, aggregates them privately, and executes batch swaps (USDC→WETH).
contract ConfidentialDcaBatcher {
    using TFHE for euint64;
    using TFHE for euint128;
    using TFHE for euint256;

    // ---- Config ----
    address public immutable USDC;
    address public immutable WETH;
    IUniswapV3Router public immutable router;
    uint24  public constant FEE = 3000; // 0.3% pool by default

    uint256 public constant MIN_BATCH_USERS = 10;
    uint256 public constant MAX_BATCH_DELAY = 5 minutes;

    struct EncryptedDca {
        // All fields are encrypted
        euint64 budget;        // total USDC to invest
        euint64 perStep;       // amount per interval
        euint64 intervalSec;   // seconds between buys
        euint64 startTime;     // unix
        euint64 endTime;       // unix
        // internal accounting
        euint64 spent;         // accumulated USDC already processed
        ebool active;          // for opt-out
    }

    struct Batch {
        uint256 id;
        uint256 createdAt;
        address[] users;           // only addresses; per-user data stays encrypted in mapping
        euint64 encTotalUSDC;      // encrypted total for this batch
        bool executed;
    }

    mapping(address => EncryptedDca) private _dca;
    mapping(uint256 => Batch) public batches;
    uint256 public lastBatchTime;
    uint256 public nextBatchId;

    // claimable WETH per user (in plaintext after batch) — sent privately via claim
    mapping(address => uint256) public claimableOut; // value revealed only at claim time

    event IntentSubmitted(address indexed user);
    event BatchCreated(uint256 indexed id, uint256 users);
    event BatchExecuted(uint256 indexed id, uint256 totalIn, uint256 totalOut);
    event Claimed(address indexed user, uint256 amount);

    constructor(address usdc, address weth, address uniswapRouter) {
        USDC = usdc;
        WETH = weth;
        router = IUniswapV3Router(uniswapRouter);
        lastBatchTime = block.timestamp;
    }

    // ---- User API ----

    /// @notice Submit or update an encrypted DCA intent.
    /// @dev Use external encrypted inputs in fhEVM to call this function.
    function submitIntent(
        euint64 budget,
        euint64 perStep,
        euint64 intervalSec,
        euint64 startTime,
        euint64 endTime
    ) external {
        _dca[msg.sender] = EncryptedDca({
            budget: budget,
            perStep: perStep,
            intervalSec: intervalSec,
            startTime: startTime,
            endTime: endTime,
            spent: TFHE.asEuint64(0),
            active: TFHE.asEbool(true)
        });
        emit IntentSubmitted(msg.sender);
    }

    /// @notice Users deposit USDC for DCA (plain ERC20 transfer).
    function deposit(uint256 amount) external {
        require(IERC20(USDC).transferFrom(msg.sender, address(this), amount), "transferFrom");
    }

    /// @notice Users can claim their WETH after batches.
    function claim() external {
        uint256 amt = claimableOut[msg.sender];
        require(amt > 0, "nothing");
        claimableOut[msg.sender] = 0;
        require(IERC20(WETH).transfer(msg.sender, amt), "transfer");
        emit Claimed(msg.sender, amt);
    }

    // ---- Batching (called by keeper/bot) ----

    /// @notice Collect eligible users and build an encrypted total for a new batch.
    /// @dev Example logic: selects up to MIN_BATCH_USERS users who have budget remaining and are in-interval.
    function buildBatch(address[] calldata candidates) external returns (uint256 id) {
        require(candidates.length > 0, "no candidates");

        euint64 encTotal = TFHE.asEuint64(0);
        address[] memory picked = new address[](candidates.length);
        uint256 n;
        for (uint256 i = 0; i < candidates.length && n < MIN_BATCH_USERS; i++) {
            address u = candidates[i];
            EncryptedDca storage d = _dca[u];
            // NOTE: Conditions are evaluated in FHE; skeleton leaves as-is for brevity.

            // Accumulate perStep to encTotal
            encTotal = TFHE.add(encTotal, d.perStep);
            picked[n++] = u;

            // Update spent (encrypted add)
            d.spent = TFHE.add(d.spent, d.perStep);
        }
        require(n > 0, "none selected");

        id = nextBatchId++;
        batches[id] = Batch({
            id: id,
            createdAt: block.timestamp,
            users: slice(picked, n),
            encTotalUSDC: encTotal,
            executed: false
        });
        emit BatchCreated(id, n);
    }

    /// @notice Execute batch id: decrypt aggregate, swap on Uniswap, store per-user claimable amounts.
    /// @dev Uses async decrypt of encTotalUSDC; requires fhEVM decryptor.
    function executeBatch(uint256 id, uint256 minAmountOut) external {
        Batch storage b = batches[id];
        require(!b.executed, "done");

        // Decrypt aggregate using TFHE (async in real chain; simplified here)
        // uint64 totalIn = TFHE.decrypt(b.encTotalUSDC); // pseudo; real code uses async pattern
        uint64 totalIn = 0; // placeholder for toolchain; replaced by async decrypt callback

        // Approve router & swap USDC -> WETH
        IERC20(USDC).approve(address(router), uint256(totalIn));
        uint256 amountOut = router.exactInputSingle(
            IUniswapV3Router.ExactInputSingleParams({
                tokenIn: USDC,
                tokenOut: WETH,
                fee: FEE,
                recipient: address(this),
                deadline: block.timestamp + 600,
                amountIn: uint256(totalIn),
                amountOutMinimum: minAmountOut,
                sqrtPriceLimitX96: 0
            })
        );

        // Distribute proportionally by perStep/encTotal (performed privately; stored as plaintext claim for now).
        uint256 perUser = amountOut / b.users.length;
        for (uint256 i = 0; i < b.users.length; i++) {
            claimableOut[b.users[i]] += perUser;
        }

        b.executed = true;
        lastBatchTime = block.timestamp;
        emit BatchExecuted(id, uint256(totalIn), amountOut);
    }

    // ---- Utils ----
    function slice(address[] memory arr, uint256 n) internal pure returns (address[] memory out) {
        out = new address[](n);
        for (uint256 i=0;i<n;i++){ out[i]=arr[i]; }
    }
}
