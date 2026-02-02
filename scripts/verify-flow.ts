import { ethers } from "hardhat";
import { time } from "@nomicfoundation/hardhat-toolbox/network-helpers";

async function main() {
    console.log("Starting Verification Script...");
    const [deployer, member1, member2, recipient] = await ethers.getSigners();

    // Deploy
    console.log("Deploying...");
    const TimelockFactory = await ethers.getContractFactory("Timelock");
    const timelock = await TimelockFactory.deploy(deployer.address, deployer.address);
    const TreasuryFactory = await ethers.getContractFactory("Treasury");
    const treasury = await TreasuryFactory.deploy(deployer.address);
    const GovFactory = await ethers.getContractFactory("DAOGovernance");
    const governance = await GovFactory.deploy(timelock.target, treasury.target);

    await timelock.grantRole(await timelock.PROPOSER_ROLE(), governance.target);
    await timelock.grantRole(await timelock.EXECUTOR_ROLE(), governance.target); // GIVEN ROLE
    await treasury.grantRole(await treasury.EXECUTOR_ROLE(), timelock.target);

    await deployer.sendTransaction({ to: treasury.target, value: ethers.parseEther("1000") });
    await governance.connect(member1).deposit({ value: ethers.parseEther("100") });

    console.log("Setup Complete.");

    // Lifecycle
    const PROPOSAL_TYPE_OPERATIONAL = 2; // Operational
    const amount = ethers.parseEther("10");

    console.log("Proposing...");
    await governance.connect(member1).propose(PROPOSAL_TYPE_OPERATIONAL, recipient.address, amount, "Test");

    const pId = 0;

    console.log("Moving time to start voting...");
    await time.increase(time.duration.days(1) + 1);

    console.log("Voting...");
    await governance.connect(member1).castVote(pId, 1);

    console.log("Moving time to end voting...");
    await time.increase(time.duration.days(3) + 1); // 3 days period

    const state = await governance.getProposalState(pId);
    console.log("State (should be 3/Succeeded):", state);
    if (Number(state) !== 3) throw new Error("State mismatch 3");

    console.log("Queueing...");
    await governance.connect(member1).queue(pId);

    const state2 = await governance.getProposalState(pId);
    console.log("State (should be 4/Queued):", state2);
    if (Number(state2) !== 4) throw new Error("State mismatch 4");

    console.log("Moving time for timelock...");
    await time.increase(time.duration.days(1) + 1); // 1 day delay

    console.log("Executing...");
    const balBefore = await ethers.provider.getBalance(recipient.address);
    await governance.connect(member1).execute(pId);
    const balAfter = await ethers.provider.getBalance(recipient.address);

    console.log("Executed.");
    console.log("Recipient Balance Diff:", ethers.formatEther(balAfter - balBefore));

    if (balAfter - balBefore !== amount) throw new Error("Amount mismatch");

    console.log("VERIFICATION PASSED");
}

main().catch((error) => {
    console.error("VERIFICATION FAILED:", error);
    process.exitCode = 1;
});
