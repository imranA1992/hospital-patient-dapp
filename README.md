# Hospital Patient Information System – Ethereum Smart Contract

A Solidity smart contract that manages hospital patient records on-chain with **role-based access control**. Built with [Hardhat](https://hardhat.org/) and compiled with `solc 0.8.20`.

## Features

| Feature | Description |
|---|---|
| **Role-based access** | Admin, Doctor, and Patient roles with granular permissions |
| **Patient registration** | Doctors register patients with profile data (name, age, gender, blood group, contact) |
| **Medical records** | Doctors create timestamped records (diagnosis, treatment, medication) for authorised patients |
| **Access control** | Patients grant/revoke individual doctors' access to their records |
| **On-chain audit trail** | Every action emits an event for off-chain indexing |

## Roles

- **Admin** (contract deployer) – registers and revokes doctors.
- **Doctor** – adds patients, creates medical records (only for authorised patients).
- **Patient** – reads own records, grants/revokes doctor access.

## Quick Start

```bash
# Install dependencies
npm install

# Compile the contract
npm run compile

# Run the test suite (21 tests)
npm test

# Deploy to a local Hardhat node
npx hardhat node                    # terminal 1
npm run deploy:local -- --network localhost   # terminal 2
```

## Project Structure

```
contracts/
  HospitalPatientInfo.sol   # Main contract
test/
  HospitalPatientInfo.test.js  # Full test suite (21 tests)
scripts/
  deploy.js                 # Deployment script
hardhat.config.js           # Hardhat configuration
```

## Contract API

### Admin Functions
- `registerDoctor(address, name, specialization)` – Register a new doctor
- `revokeDoctor(address)` – Revoke a doctor's registration

### Doctor Functions
- `addPatient(address, name, age, gender, bloodGroup, contact)` – Register a patient
- `createRecord(patientId, diagnosis, treatment, medication)` – Add a medical record

### Patient Functions
- `grantAccess(patientId, doctorAddress)` – Authorise a doctor
- `revokeAccess(patientId, doctorAddress)` – Revoke a doctor's access

### View Functions
- `getPatient(patientId)` – Get patient profile
- `getRecords(patientId)` – Get all medical records
- `getRecord(patientId, index)` – Get a single record
- `getRecordCount(patientId)` – Record count
- `isAuthorised(patientId, doctorAddress)` – Check authorisation
- `getDoctor(address)` – Get doctor details
- `totalPatients()` – Total registered patients
- `getPatientIdByAddress(address)` – Look up patient ID

## License

MIT
