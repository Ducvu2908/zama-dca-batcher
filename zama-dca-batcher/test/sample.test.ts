
import { expect } from "chai";
import { ethers } from "hardhat";

describe("ConfidentialDcaBatcher", function () {
  it("deploys", async function () {
    const [owner] = await ethers.getSigners();
    const c = await (await ethers.getContractFactory("ConfidentialDcaBatcher")).deploy(
      ethers.ZeroAddress, ethers.ZeroAddress, owner.address
    );
    expect(await c.getAddress()).to.be.a("string");
  });
});
