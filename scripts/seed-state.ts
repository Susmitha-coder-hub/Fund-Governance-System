import { ethers } from "hardhat";

async function main() {
    const [deployer] = await ethers.getSigners();

    // Addresses must be filled in after deployment, or we run this on localhost 
    // where we can fetch deployments if we saved them. 
    // For simplicity, we'll fetch attached contracts assuming localhost state or we can redeploy here.
    // Actually, standard pattern is to use hardhat-deploy or just run this against specific addresses.
    // Let's assume the user runs `npx hardhat run scripts/seed-state.ts --network localhost` 
    // AFTER `npx hardhat run scripts/deploy.ts`.
    // BUT without saving addresses to a file, we can't know them. 
    // So I'll combine deployment and seeding OR expect addresses via env.
    // Let's make this standalone for "fresh start" seeding on local node.

    // Just use the logic from deploy.ts basically
    console.log("Running seed script... (Redeploying for fresh state)");

    // ... Copy deployment logic ... (abbreviated)
    const Timelock = await ethers.getContractFactory("Timelock");
    const timelock = await Timelock.deploy(deployer.address, deployer.address);

    const Treasury = await ethers.getContractFactory("Treasury");
    const treasury = await Treasury.deploy(deployer.address);

    const Governance = await ethers.getContractFactory("DAOGovernance");
    const governance = await Governance.deploy(timelock.target, treasury.target);

    await timelock.grantRole(await timelock.PROPOSER_ROLE(), governance.target);
    await treasury.grantRole(await treasury.EXECUTOR_ROLE(), timelock.target);

    console.log("Contracts Deployed for Seeding");

    // Seed Data
    const [admin, member1, member2, recipient] = await ethers.getSigners();

    // Fund Treasury
    await deployer.sendTransaction({ to: treasury.target, value: ethers.parseEther("500") });
    console.log("Treasury funded with 500 ETH");

    // Stake
    console.log("Staking...");
    await governance.connect(member1).deposit({ value: ethers.parseEther("100") }); // Sqrt(100) = 10
    await governance.connect(member2).deposit({ value: ethers.parseEther("400") }); // Sqrt(400) = 20

    // Propose
    console.log("Creating Proposal...");
    await governance.connect(member1).propose(
        2, // Operational
        recipient.address,
        ethers.parseEther("5"),
        "Seed Proposal: Buy Servers"
    );

    console.log("Seeding Complete. Governance at:", governance.target);
}

main().catch((error) => {
    console.error(error);
    process.exitCode = 1;
});
