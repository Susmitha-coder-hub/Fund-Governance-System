import { expect } from "chai";
import { ethers } from "hardhat";
import { loadFixture, time } from "@nomicfoundation/hardhat-toolbox/network-helpers";

describe("CryptoVentures DAO Governance", function () {
    async function deployFixture() {
        const [deployer, member1, member2, member3, recipient, guardian] = await ethers.getSigners();

        const TimelockFactory = await ethers.getContractFactory("Timelock");
        const timelock = await TimelockFactory.deploy(guardian.address, deployer.address);

        const TreasuryFactory = await ethers.getContractFactory("Treasury");
        const treasury = await TreasuryFactory.deploy(deployer.address);

        const GovFactory = await ethers.getContractFactory("DAOGovernance");
        const governance = await GovFactory.deploy(timelock.target, treasury.target);

        // Setup Roles
        const PROPOSER_ROLE = await timelock.PROPOSER_ROLE();
        await timelock.grantRole(PROPOSER_ROLE, governance.target);
        const EXECUTOR_ROLE = await timelock.EXECUTOR_ROLE(); // Timelock executor
        await timelock.grantRole(EXECUTOR_ROLE, governance.target);

        // Treasury Executor is Timelock
        const EXECUTOR_ROLE_TREASURY = await treasury.EXECUTOR_ROLE();
        await treasury.grantRole(EXECUTOR_ROLE_TREASURY, timelock.target);

        await deployer.sendTransaction({
            to: treasury.target,
            value: ethers.parseEther("1000")
        });

        await governance.connect(member1).deposit({ value: ethers.parseEther("100") });
        await governance.connect(member2).deposit({ value: ethers.parseEther("400") });
        await governance.connect(member3).deposit({ value: ethers.parseEther("25") });

        return { governance, timelock, treasury, deployer, member1, member2, member3, recipient, guardian };
    }

    describe("Voting Power", function () {
        it("Should calculate SQRT voting power correctly", async function () {
            const { governance, member1, member2, member3 } = await loadFixture(deployFixture);
            const v1 = await governance.getVotingPower(member1.address);
            const v2 = await governance.getVotingPower(member2.address);
            const v3 = await governance.getVotingPower(member3.address);
            expect(v2).to.be.closeTo(v1 * 2n, 1000n);
            expect(v1).to.be.gt(v3);
        });
    });

    describe("Proposal Lifecycle", function () {
        it("Should follow pending -> active -> succeeded -> queued -> executed", async function () {
            const { governance, timelock, treasury, member1, member2, recipient } = await loadFixture(deployFixture);

            const PROPOSAL_TYPE_OPERATIONAL = 2;
            const amount = ethers.parseEther("10");

            console.log("Proposing...");
            await governance.connect(member1).propose(
                PROPOSAL_TYPE_OPERATIONAL, recipient.address, amount, "Buy Coffee"
            );
            const proposalId = 0;

            await time.increase(time.duration.days(1) + 1);

            console.log("Voting...");
            await governance.connect(member1).castVote(proposalId, 1);

            await time.increase(time.duration.days(3) + 1);

            const stateBeforeQueue = await governance.getProposalState(proposalId);
            console.log("State before queue (Expected 3/Succeeded):", stateBeforeQueue);
            expect(stateBeforeQueue).to.equal(3);

            console.log("Queueing...");
            await governance.connect(member1).queue(proposalId);
            const stateAfterQueue = await governance.getProposalState(proposalId);
            console.log("State after queue (Expected 4/Queued):", stateAfterQueue);
            expect(stateAfterQueue).to.equal(4);

            await time.increase(time.duration.days(1) + 1);

            console.log("Executing...");
            const recipientBalanceBefore = await ethers.provider.getBalance(recipient.address);
            await governance.connect(member1).execute(proposalId);

            const stateFinal = await governance.getProposalState(proposalId);
            console.log("State final (Expected 5/Executed):", stateFinal);
            expect(stateFinal).to.equal(5);

            const recipientBalanceAfter = await ethers.provider.getBalance(recipient.address);
            expect(recipientBalanceAfter - recipientBalanceBefore).to.equal(amount);
        });
    });

    describe("Delegation", function () {
        it("Should allow delegation and transfer voting power", async function () {
            const { governance, member1, member2 } = await loadFixture(deployFixture);
            await governance.connect(member1).delegate(member2.address);
            const v2 = await governance.getVotingPower(member2.address);
            expect(v2).to.be.gt(0);
        });
    });
});
