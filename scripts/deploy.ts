import { ethers } from "hardhat";

async function main() {
    const [deployer] = await ethers.getSigners();
    console.log("Deploying contracts with the account:", deployer.address);

    // 1. Deploy Timelock
    const guardianAddress = deployer.address;
    const Timelock = await ethers.getContractFactory("Timelock");
    const timelock = await Timelock.deploy(guardianAddress, deployer.address);
    await timelock.waitForDeployment();
    console.log("Timelock deployed to:", timelock.target);

    // 2. Deploy Treasury
    const Treasury = await ethers.getContractFactory("Treasury");
    const treasury = await Treasury.deploy(deployer.address);
    await treasury.waitForDeployment();
    console.log("Treasury deployed to:", treasury.target);

    // 3. Deploy Governance
    const Governance = await ethers.getContractFactory("DAOGovernance");
    const governance = await Governance.deploy(timelock.target, treasury.target);
    await governance.waitForDeployment();
    console.log("Governance deployed to:", governance.target);

    // 4. Setup Roles
    console.log("Setting up roles...");

    // Timelock Roles
    const PROPOSER_ROLE = await timelock.PROPOSER_ROLE();
    const EXECUTOR_ROLE = await timelock.EXECUTOR_ROLE();
    await timelock.grantRole(PROPOSER_ROLE, governance.target).then(tx => tx.wait());
    await timelock.grantRole(EXECUTOR_ROLE, governance.target).then(tx => tx.wait());
    console.log("Granted PROPOSER & EXECUTOR to Governance on Timelock");

    // Treasury Roles
    const EXECUTOR_ROLE_TREASURY = await treasury.EXECUTOR_ROLE();
    await treasury.grantRole(EXECUTOR_ROLE_TREASURY, timelock.target).then(tx => tx.wait());
    console.log("Granted EXECUTOR_ROLE to Timelock on Treasury");

    console.log("Deployment Complete!");
    console.log({
        Timelock: timelock.target,
        Treasury: treasury.target,
        Governance: governance.target,
    });
}

main().catch((error) => {
    console.error(error);
    process.exitCode = 1;
});
