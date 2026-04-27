// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title HospitalPatientInfo
 * @notice Manages hospital patient records on-chain with role-based access control.
 *
 * Roles
 * ─────
 *  - Admin   : contract deployer; can register / revoke doctors.
 *  - Doctor  : can add patients, create medical records, and read records
 *              for patients they are authorised to treat.
 *  - Patient : can grant / revoke a doctor's access to their records and
 *              read their own records.
 *
 * Data stored
 * ───────────
 *  - Patient profile  (name, age, gender, blood group, contact)
 *  - Medical records  (diagnosis, treatment, medication, timestamp, doctor)
 */
contract HospitalPatientInfo {
    // ──────────────────────────────────────────────
    //  Types
    // ──────────────────────────────────────────────

    enum Gender { Male, Female, Other }

    struct Patient {
        uint256 id;
        string  name;
        uint8   age;
        Gender  gender;
        string  bloodGroup;
        string  contact;
        address walletAddress;
        bool    exists;
    }

    struct MedicalRecord {
        uint256 id;
        uint256 patientId;
        string  diagnosis;
        string  treatment;
        string  medication;
        uint256 timestamp;
        address doctor;
    }

    struct Doctor {
        address walletAddress;
        string  name;
        string  specialization;
        bool    exists;
    }

    // ──────────────────────────────────────────────
    //  State
    // ──────────────────────────────────────────────

    address public admin;

    uint256 private _nextPatientId;
    uint256 private _nextRecordId;

    mapping(uint256 => Patient)                         private patients;
    mapping(address => uint256)                         private patientAddressToId;
    mapping(address => bool)                              private isRegisteredPatient;
    mapping(uint256 => MedicalRecord[])                 private medicalRecords;
    mapping(address => Doctor)                          private doctors;
    // patientId => doctorAddress => authorised?
    mapping(uint256 => mapping(address => bool))        private authorisedDoctors;

    uint256[] private patientIds;

    // ──────────────────────────────────────────────
    //  Events
    // ──────────────────────────────────────────────

    event DoctorRegistered(address indexed doctor, string name);
    event DoctorRevoked(address indexed doctor);
    event PatientAdded(uint256 indexed patientId, string name, address indexed addedBy);
    event RecordCreated(uint256 indexed recordId, uint256 indexed patientId, address indexed doctor);
    event AccessGranted(uint256 indexed patientId, address indexed doctor);
    event AccessRevoked(uint256 indexed patientId, address indexed doctor);

    // ──────────────────────────────────────────────
    //  Modifiers
    // ──────────────────────────────────────────────

    modifier onlyAdmin() {
        require(msg.sender == admin, "Caller is not admin");
        _;
    }

    modifier onlyDoctor() {
        require(doctors[msg.sender].exists, "Caller is not a registered doctor");
        _;
    }

    modifier onlyPatient(uint256 _patientId) {
        require(
            patients[_patientId].exists &&
            patients[_patientId].walletAddress == msg.sender,
            "Caller is not the patient"
        );
        _;
    }

    modifier patientExists(uint256 _patientId) {
        require(patients[_patientId].exists, "Patient does not exist");
        _;
    }

    modifier hasAccess(uint256 _patientId) {
        require(
            authorisedDoctors[_patientId][msg.sender] ||
            patients[_patientId].walletAddress == msg.sender ||
            msg.sender == admin,
            "Not authorised to access this patient's records"
        );
        _;
    }

    // ──────────────────────────────────────────────
    //  Constructor
    // ──────────────────────────────────────────────

    constructor() {
        admin = msg.sender;
    }

    // ──────────────────────────────────────────────
    //  Admin functions
    // ──────────────────────────────────────────────

    /// @notice Register a new doctor.
    function registerDoctor(
        address _doctor,
        string calldata _name,
        string calldata _specialization
    ) external onlyAdmin {
        require(!doctors[_doctor].exists, "Doctor already registered");
        doctors[_doctor] = Doctor({
            walletAddress: _doctor,
            name: _name,
            specialization: _specialization,
            exists: true
        });
        emit DoctorRegistered(_doctor, _name);
    }

    /// @notice Revoke a doctor's registration.
    function revokeDoctor(address _doctor) external onlyAdmin {
        require(doctors[_doctor].exists, "Doctor not registered");
        delete doctors[_doctor];
        emit DoctorRevoked(_doctor);
    }

    // ──────────────────────────────────────────────
    //  Doctor functions
    // ──────────────────────────────────────────────

    /// @notice Add a new patient to the system.
    function addPatient(
        address _patientAddress,
        string calldata _name,
        uint8 _age,
        Gender _gender,
        string calldata _bloodGroup,
        string calldata _contact
    ) external onlyDoctor returns (uint256 patientId) {
        require(!isRegisteredPatient[_patientAddress], "Patient address already registered");

        patientId = _nextPatientId++;
        patients[patientId] = Patient({
            id: patientId,
            name: _name,
            age: _age,
            gender: _gender,
            bloodGroup: _bloodGroup,
            contact: _contact,
            walletAddress: _patientAddress,
            exists: true
        });
        patientAddressToId[_patientAddress] = patientId;
        isRegisteredPatient[_patientAddress] = true;
        patientIds.push(patientId);

        // The registering doctor is automatically authorised.
        authorisedDoctors[patientId][msg.sender] = true;

        emit PatientAdded(patientId, _name, msg.sender);
    }

    /// @notice Create a medical record for an authorised patient.
    function createRecord(
        uint256 _patientId,
        string calldata _diagnosis,
        string calldata _treatment,
        string calldata _medication
    )
        external
        onlyDoctor
        patientExists(_patientId)
        hasAccess(_patientId)
        returns (uint256 recordId)
    {
        recordId = _nextRecordId++;
        medicalRecords[_patientId].push(MedicalRecord({
            id: recordId,
            patientId: _patientId,
            diagnosis: _diagnosis,
            treatment: _treatment,
            medication: _medication,
            timestamp: block.timestamp,
            doctor: msg.sender
        }));
        emit RecordCreated(recordId, _patientId, msg.sender);
    }

    // ──────────────────────────────────────────────
    //  Patient functions  (access management)
    // ──────────────────────────────────────────────

    /// @notice Patient grants a doctor access to their records.
    function grantAccess(uint256 _patientId, address _doctor)
        external
        onlyPatient(_patientId)
    {
        require(doctors[_doctor].exists, "Address is not a registered doctor");
        authorisedDoctors[_patientId][_doctor] = true;
        emit AccessGranted(_patientId, _doctor);
    }

    /// @notice Patient revokes a doctor's access.
    function revokeAccess(uint256 _patientId, address _doctor)
        external
        onlyPatient(_patientId)
    {
        authorisedDoctors[_patientId][_doctor] = false;
        emit AccessRevoked(_patientId, _doctor);
    }

    // ──────────────────────────────────────────────
    //  View / pure helpers
    // ──────────────────────────────────────────────

    /// @notice Get a patient's profile.
    function getPatient(uint256 _patientId)
        external
        view
        patientExists(_patientId)
        hasAccess(_patientId)
        returns (Patient memory)
    {
        return patients[_patientId];
    }

    /// @notice Get all medical records for a patient.
    function getRecords(uint256 _patientId)
        external
        view
        patientExists(_patientId)
        hasAccess(_patientId)
        returns (MedicalRecord[] memory)
    {
        return medicalRecords[_patientId];
    }

    /// @notice Get a single medical record by index.
    function getRecord(uint256 _patientId, uint256 _index)
        external
        view
        patientExists(_patientId)
        hasAccess(_patientId)
        returns (MedicalRecord memory)
    {
        require(_index < medicalRecords[_patientId].length, "Record index out of bounds");
        return medicalRecords[_patientId][_index];
    }

    /// @notice Return the total number of records for a patient.
    function getRecordCount(uint256 _patientId)
        external
        view
        patientExists(_patientId)
        hasAccess(_patientId)
        returns (uint256)
    {
        return medicalRecords[_patientId].length;
    }

    /// @notice Check whether a doctor is authorised for a patient.
    function isAuthorised(uint256 _patientId, address _doctor)
        external
        view
        returns (bool)
    {
        return authorisedDoctors[_patientId][_doctor];
    }

    /// @notice Get doctor details.
    function getDoctor(address _doctor) external view returns (Doctor memory) {
        require(doctors[_doctor].exists, "Doctor not registered");
        return doctors[_doctor];
    }

    /// @notice Total number of patients registered.
    function totalPatients() external view returns (uint256) {
        return patientIds.length;
    }

    /// @notice Look up patient ID by wallet address.
    function getPatientIdByAddress(address _addr) external view returns (uint256) {
        require(isRegisteredPatient[_addr], "No patient found for this address");
        return patientAddressToId[_addr];
    }
}
