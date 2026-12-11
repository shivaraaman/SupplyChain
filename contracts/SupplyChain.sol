pragma solidity >=0.8.10 <0.8.21;


contract supplyChain {
    address public admin;   // Deployer; the only account allowed to register participants

    uint32 public product_id = 0;   // Product ID
    uint32 public participant_id = 0;   // Participant ID
    uint32 public owner_id = 0;   // Ownership ID

    bytes32 private constant MANUFACTURER = keccak256("Manufacturer");
    bytes32 private constant SUPPLIER = keccak256("Supplier");
    bytes32 private constant CONSUMER = keccak256("Consumer");

    struct product {
        string modelNumber;
        string partNumber;
        string serialNumber;
        address productOwner;
        uint32 cost;
        uint32 mfgTimeStamp;
    }

    mapping(uint32 => product) public products;

    // Identity is the participant's wallet address (msg.sender). No passwords are stored:
    // everything on-chain is public, so a stored password would protect nothing.
    struct participant {
        string userName;
        string participantType;
        address participantAddress;
    }
    mapping(uint32 => participant) public participants;
    mapping(address => bool) public isRegistered;

    struct ownership {
        uint32 productId;
        uint32 ownerId;
        uint32 trxTimeStamp;
        address productOwner;
    }
    mapping(uint32 => ownership) public ownerships; // ownerships by ownership ID (owner_id)
    mapping(uint32 => uint32[]) public productTrack;  // ownerships by Product ID (product_id) / Movement track for a product

    event ParticipantAdded(uint32 participantId, address participantAddress, string participantType);
    event ProductAdded(uint32 productId, uint32 manufacturerId);
    event TransferOwnership(uint32 productId);

    constructor() {
        admin = msg.sender;
    }

    modifier onlyAdmin() {
        require(msg.sender == admin, "Only admin can register participants");
        _;
    }

    modifier onlyOwner(uint32 _productId) {
        require(_productId < product_id, "Product does not exist");
        require(msg.sender == products[_productId].productOwner, "Caller does not own this product");
        _;
    }

    function _typeHash(string memory _pType) private pure returns (bytes32) {
        return keccak256(abi.encodePacked(_pType));
    }

    function addParticipant(string memory _name, address _pAdd, string memory _pType) public onlyAdmin returns (uint32) {
        bytes32 t = _typeHash(_pType);
        require(t == MANUFACTURER || t == SUPPLIER || t == CONSUMER, "Type must be Manufacturer, Supplier or Consumer");
        require(_pAdd != address(0), "Invalid participant address");
        require(!isRegistered[_pAdd], "Address already registered");

        uint32 userId = participant_id++;
        participants[userId].userName = _name;
        participants[userId].participantAddress = _pAdd;
        participants[userId].participantType = _pType;
        isRegistered[_pAdd] = true;

        emit ParticipantAdded(userId, _pAdd, _pType);
        return userId;
    }

    function getParticipant(uint32 _participant_id) public view returns (string memory,address,string memory) {
        return (participants[_participant_id].userName,
                participants[_participant_id].participantAddress,
                participants[_participant_id].participantType);
    }

    function addProduct(uint32 _ownerId,
                        string memory _modelNumber,
                        string memory _partNumber,
                        string memory _serialNumber,
                        uint32 _productCost) public returns (uint32) {
        participant storage m = participants[_ownerId];
        require(_typeHash(m.participantType) == MANUFACTURER, "Owner is not a Manufacturer");
        require(msg.sender == m.participantAddress, "Caller is not this Manufacturer");

        uint32 productId = product_id++;

        products[productId].modelNumber = _modelNumber;
        products[productId].partNumber = _partNumber;
        products[productId].serialNumber = _serialNumber;
        products[productId].cost = _productCost;
        products[productId].productOwner = m.participantAddress;
        products[productId].mfgTimeStamp = uint32(block.timestamp);

        // The manufacturer is the first entry in the product's provenance.
        _recordOwnership(productId, _ownerId, m.participantAddress);

        emit ProductAdded(productId, _ownerId);
        return productId;
    }

    function getProduct(uint32 _productId) public view returns (string memory,string memory,string memory,uint32,address,uint32){
        return (products[_productId].modelNumber,
                products[_productId].partNumber,
                products[_productId].serialNumber,
                products[_productId].cost,
                products[_productId].productOwner,
                products[_productId].mfgTimeStamp);
    }

    // Allowed hand-offs: Manufacturer -> Supplier, Supplier -> Supplier, Supplier -> Consumer.
    function newOwner(uint32 _user1Id,uint32 _user2Id, uint32 _prodId) onlyOwner(_prodId) public returns (bool) {
        participant storage p1 = participants[_user1Id];
        participant storage p2 = participants[_user2Id];
        require(msg.sender == p1.participantAddress, "Caller is not the sending participant");

        bytes32 t1 = _typeHash(p1.participantType);
        bytes32 t2 = _typeHash(p2.participantType);
        require((t1 == MANUFACTURER && t2 == SUPPLIER)
             || (t1 == SUPPLIER && t2 == SUPPLIER)
             || (t1 == SUPPLIER && t2 == CONSUMER), "Transfer not allowed between these participant types");

        products[_prodId].productOwner = p2.participantAddress;
        _recordOwnership(_prodId, _user2Id, p2.participantAddress);
        emit TransferOwnership(_prodId);

        return true;
    }

    function _recordOwnership(uint32 _prodId, uint32 _ownerId, address _owner) private {
        uint32 ownership_id = owner_id++;
        ownerships[ownership_id].productId = _prodId;
        ownerships[ownership_id].productOwner = _owner;
        ownerships[ownership_id].ownerId = _ownerId;
        ownerships[ownership_id].trxTimeStamp = uint32(block.timestamp);
        productTrack[_prodId].push(ownership_id);
    }

   function getProvenance(uint32 _prodId) external view returns (uint32[] memory) {

       return productTrack[_prodId];
    }

    function getOwnership(uint32 _regId)  public view returns (uint32,uint32,address,uint32) {

        ownership memory r = ownerships[_regId];

         return (r.productId,r.ownerId,r.productOwner,r.trxTimeStamp);
    }

    // Replaces the old password check: a participant proves who they are by sending
    // from their registered wallet. Returns true if the caller is participant _uid of type _utype.
    function authenticateParticipant(uint32 _uid, string memory _utype) public view returns (bool){
        return participants[_uid].participantAddress == msg.sender
            && msg.sender != address(0)
            && _typeHash(participants[_uid].participantType) == _typeHash(_utype);
    }
}
