const { expect } = require("chai");
const { ethers } = require("hardhat");

describe("HospitalPatientInfo", function () {
  let contract;
  let admin, doctor1, doctor2, patient1, patient2, stranger;

  beforeEach(async function () {
    [admin, doctor1, doctor2, patient1, patient2, stranger] =
      await ethers.getSigners();

    const Factory = await ethers.getContractFactory("HospitalPatientInfo");
    contract = await Factory.deploy();
  });

  // ────────── Admin ──────────

  describe("Admin – doctor management", function () {
    it("should register a doctor", async function () {
      await expect(
        contract.registerDoctor(doctor1.address, "Dr. Alice", "Cardiology")
      )
        .to.emit(contract, "DoctorRegistered")
        .withArgs(doctor1.address, "Dr. Alice");

      const doc = await contract.getDoctor(doctor1.address);
      expect(doc.name).to.equal("Dr. Alice");
      expect(doc.specialization).to.equal("Cardiology");
    });

    it("should revert when registering the same doctor twice", async function () {
      await contract.registerDoctor(doctor1.address, "Dr. Alice", "Cardiology");
      await expect(
        contract.registerDoctor(doctor1.address, "Dr. Alice", "Cardiology")
      ).to.be.revertedWith("Doctor already registered");
    });

    it("should revoke a doctor", async function () {
      await contract.registerDoctor(doctor1.address, "Dr. Alice", "Cardiology");
      await expect(contract.revokeDoctor(doctor1.address))
        .to.emit(contract, "DoctorRevoked")
        .withArgs(doctor1.address);

      await expect(contract.getDoctor(doctor1.address)).to.be.revertedWith(
        "Doctor not registered"
      );
    });

    it("should revert if non-admin tries to register a doctor", async function () {
      await expect(
        contract
          .connect(stranger)
          .registerDoctor(doctor1.address, "Dr. Alice", "Cardiology")
      ).to.be.revertedWith("Caller is not admin");
    });
  });

  // ────────── Doctor ──────────

  describe("Doctor – patient management", function () {
    beforeEach(async function () {
      await contract.registerDoctor(doctor1.address, "Dr. Alice", "Cardiology");
    });

    it("should add a patient", async function () {
      const tx = await contract
        .connect(doctor1)
        .addPatient(patient1.address, "Bob", 45, 0, "O+", "555-1234");

      await expect(tx)
        .to.emit(contract, "PatientAdded")
        .withArgs(0, "Bob", doctor1.address);

      expect(await contract.totalPatients()).to.equal(1);
    });

    it("should auto-authorise registering doctor", async function () {
      await contract
        .connect(doctor1)
        .addPatient(patient1.address, "Bob", 45, 0, "O+", "555-1234");

      expect(await contract.isAuthorised(0, doctor1.address)).to.be.true;
    });

    it("should revert if non-doctor tries to add a patient", async function () {
      await expect(
        contract
          .connect(stranger)
          .addPatient(patient1.address, "Bob", 45, 0, "O+", "555-1234")
      ).to.be.revertedWith("Caller is not a registered doctor");
    });
  });

  // ────────── Medical records ──────────

  describe("Doctor – medical records", function () {
    beforeEach(async function () {
      await contract.registerDoctor(doctor1.address, "Dr. Alice", "Cardiology");
      await contract
        .connect(doctor1)
        .addPatient(patient1.address, "Bob", 45, 0, "O+", "555-1234");
    });

    it("should create a medical record", async function () {
      const tx = await contract
        .connect(doctor1)
        .createRecord(0, "Hypertension", "Medication", "Amlodipine 5mg");

      await expect(tx)
        .to.emit(contract, "RecordCreated")
        .withArgs(0, 0, doctor1.address);

      const count = await contract.connect(doctor1).getRecordCount(0);
      expect(count).to.equal(1);
    });

    it("should retrieve records", async function () {
      await contract
        .connect(doctor1)
        .createRecord(0, "Hypertension", "Medication", "Amlodipine 5mg");

      await contract
        .connect(doctor1)
        .createRecord(0, "Diabetes", "Insulin therapy", "Insulin Glargine");

      const records = await contract.connect(doctor1).getRecords(0);
      expect(records.length).to.equal(2);
      expect(records[0].diagnosis).to.equal("Hypertension");
      expect(records[1].diagnosis).to.equal("Diabetes");
    });

    it("should retrieve a single record by index", async function () {
      await contract
        .connect(doctor1)
        .createRecord(0, "Hypertension", "Medication", "Amlodipine 5mg");

      const rec = await contract.connect(doctor1).getRecord(0, 0);
      expect(rec.diagnosis).to.equal("Hypertension");
      expect(rec.doctor).to.equal(doctor1.address);
    });

    it("should revert on out-of-bounds record index", async function () {
      await expect(
        contract.connect(doctor1).getRecord(0, 0)
      ).to.be.revertedWith("Record index out of bounds");
    });

    it("should revert when unauthorised doctor creates a record", async function () {
      await contract.registerDoctor(
        doctor2.address,
        "Dr. Charlie",
        "Neurology"
      );

      await expect(
        contract
          .connect(doctor2)
          .createRecord(0, "Migraine", "Rest", "Sumatriptan")
      ).to.be.revertedWith("Not authorised to access this patient's records");
    });
  });

  // ────────── Patient access control ──────────

  describe("Patient – access control", function () {
    beforeEach(async function () {
      await contract.registerDoctor(doctor1.address, "Dr. Alice", "Cardiology");
      await contract.registerDoctor(
        doctor2.address,
        "Dr. Charlie",
        "Neurology"
      );
      await contract
        .connect(doctor1)
        .addPatient(patient1.address, "Bob", 45, 0, "O+", "555-1234");
    });

    it("patient can grant access to another doctor", async function () {
      await expect(contract.connect(patient1).grantAccess(0, doctor2.address))
        .to.emit(contract, "AccessGranted")
        .withArgs(0, doctor2.address);

      expect(await contract.isAuthorised(0, doctor2.address)).to.be.true;
    });

    it("newly authorised doctor can create records", async function () {
      await contract.connect(patient1).grantAccess(0, doctor2.address);
      await contract
        .connect(doctor2)
        .createRecord(0, "Migraine", "Rest", "Sumatriptan");

      const count = await contract.connect(doctor2).getRecordCount(0);
      expect(count).to.equal(1);
    });

    it("patient can revoke access", async function () {
      await contract.connect(patient1).grantAccess(0, doctor2.address);
      await expect(contract.connect(patient1).revokeAccess(0, doctor2.address))
        .to.emit(contract, "AccessRevoked")
        .withArgs(0, doctor2.address);

      expect(await contract.isAuthorised(0, doctor2.address)).to.be.false;
    });

    it("patient can read their own records", async function () {
      await contract
        .connect(doctor1)
        .createRecord(0, "Hypertension", "Medication", "Amlodipine 5mg");

      const p = await contract.connect(patient1).getPatient(0);
      expect(p.name).to.equal("Bob");

      const records = await contract.connect(patient1).getRecords(0);
      expect(records.length).to.equal(1);
    });

    it("stranger cannot read patient records", async function () {
      await expect(
        contract.connect(stranger).getPatient(0)
      ).to.be.revertedWith(
        "Not authorised to access this patient's records"
      );
    });

    it("revoked doctor cannot create records", async function () {
      await contract.connect(patient1).grantAccess(0, doctor2.address);
      await contract.connect(patient1).revokeAccess(0, doctor2.address);

      await expect(
        contract
          .connect(doctor2)
          .createRecord(0, "Migraine", "Rest", "Sumatriptan")
      ).to.be.revertedWith("Not authorised to access this patient's records");
    });

    it("non-patient cannot grant access", async function () {
      await expect(
        contract.connect(stranger).grantAccess(0, doctor2.address)
      ).to.be.revertedWith("Caller is not the patient");
    });
  });

  // ────────── Lookup helpers ──────────

  describe("Lookup helpers", function () {
    beforeEach(async function () {
      await contract.registerDoctor(doctor1.address, "Dr. Alice", "Cardiology");
      await contract
        .connect(doctor1)
        .addPatient(patient1.address, "Bob", 45, 0, "O+", "555-1234");
    });

    it("should look up patient ID by address", async function () {
      const pid = await contract.getPatientIdByAddress(patient1.address);
      expect(pid).to.equal(0);
    });

    it("should revert for unknown address", async function () {
      await expect(
        contract.getPatientIdByAddress(stranger.address)
      ).to.be.revertedWith("No patient found for this address");
    });
  });
});
