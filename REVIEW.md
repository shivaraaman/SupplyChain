# SupplyChain — code review and task list

Reviewed: `github.com/shivaraaman/SupplyChain` @ `15cfcc8` (4 commits), 2026-12-11.

## What the repo is

A Truffle project with three Solidity contracts (compiled with solc 0.8.10):

| File | Contract | Purpose |
|---|---|---|
| `contracts/SupplyChain.sol` | `supplyChain` | Participants (Manufacturer / Supplier / Consumer), products, ownership transfers, provenance |
| `contracts/erc20Interface.sol` | `ERC20Interface` | Abstract ERC-20 interface |
| `contracts/erc20Tokens.sol` | `ERC20Token` | Hand-written ERC-20 token ("TotalSem") |
| `contracts/Migration.sol` | `Migrations` | Truffle migration bookkeeping |

There is no front end, no `package.json`, no tests (`test/` holds only `.gitkeep`), and `build/` artifacts are committed.

## Findings

### Will not build

1. **Stray `f` at the end of `contracts/erc20Tokens.sol`**: the last line is `f` after the closing `}`, which is a compile error. The committed `build/` files predate it.
2. **Import name doesn't match the file's case**: `import "./erc20interface.sol"` but the file is `erc20Interface.sol`. It works on Windows but fails on Linux/macOS and in CI.

### Security / logic (critical)

3. **Passwords are stored in plain text on a public chain.** `participants[id].password` is readable by anyone (via storage slots, the tx input data of `addParticipant`, and block explorers). `authenticateParticipant` gives no real security. Use `msg.sender` (wallet signature) as the identity and drop passwords.
4. **Anyone can register anyone.** `addParticipant` has no access control: any address can create a "Manufacturer" and point it at any address.
5. **Anyone can mint products for any manufacturer.** `addProduct` checks only that `_ownerId` is of type Manufacturer, not that `msg.sender` is that manufacturer.
6. **`newOwner` trusts caller-supplied roles.** `onlyOwner` checks that `msg.sender` owns the product, but `_user1Id` is never checked against `msg.sender`. A Consumer who owns a product can pass any Manufacturer/Supplier id as `_user1Id` and move it on, which breaks the Manufacturer→Supplier→Consumer flow.
7. **Failures are silent.** `addProduct` returns `0` on failure, which is also a valid product id. `newOwner` returns `false` instead of reverting, so the transaction "succeeds", and `owner_id` is still incremented, leaving gaps. Use `require`/custom errors.
8. **Provenance starts at the second owner.** Creating a product does not push an ownership record, so `getProvenance` never shows the manufacturer.
9. `onlyOwner` reverts with an empty message (`""`).

### Design / quality

10. **The ERC-20 token is not wired into the supply chain at all.** No payment happens on transfer, although the README says the system is "powered by" the token.
11. ERC-20: `totSupply` in the interface is a public variable that is never set and always reads 0, alongside `totalSupply()`. There is no zero-address check on `transfer`/`transferFrom`. Initial supply `10000` with 18 decimals is 0.00000000000001 tokens (likely meant `10000 * 10**18`). Replace the custom code with OpenZeppelin `ERC20`.
12. `newOwner` repeats the same 8-line block in three branches. Collapse it into an allowed-transition check plus one write path.
13. Role strings are compared with `keccak256` on every call. Use an `enum Role`.
14. Timestamps are `uint32` (overflow in 2106) and `cost` is `uint32`. Use `uint64`/`uint256`.
15. Naming: the contract `supplyChain` is lowercase and does not match its file. The file `Migration.sol` holds `Migrations`. `constructor() public` gives a warning on 0.8.
16. Version mismatch: pragma `<0.8.21` excludes 0.8.21, but the README claims "Solidity v0.8.21"; the config pins 0.8.10.

### Tooling / repo hygiene

17. Truffle and Ganache were sunset by Consensys (2023). Migrate to **Hardhat** or **Foundry**.
18. README targets Rinkeby/Goerli, both shut down. Use **Sepolia** (or Holesky).
19. No tests, no `package.json`, no `.gitignore`. `build/` is committed and contains absolute local paths (`D:\BLOCKCHAIN\...`).
20. `truffle-config.js` is the 6 KB default template with comments.
21. README: no setup or run instructions, no contract API, no architecture diagram.

## Task list

Earlier chats: I searched all your Claude Code sessions and local transcripts. None mentions this repo (`shivaraaman/SupplyChain`, `supplyChain.sol`, `TotalSem`). The only nearby work is **Metasupply** (ICP/DFX document-proof dApp, `D:\PROJECTS\Metasupply`), which is a separate project. The tasks below come from this review and the README's own "future iterations" line.

**P0: make it build and safe**
- [x] Remove the stray `f` and fix the import case
- [x] Remove passwords; identify participants by `msg.sender`
- [x] Add an admin/owner role for `addParticipant`; require `msg.sender` to match the acting participant in `addProduct` and `newOwner`
- [x] Replace `return 0/false` with reverts; record the manufacturer as the first provenance entry

P0 API changes (callers/front ends must update):
- `addParticipant(name, address, type)`: the password argument is removed. Only `admin` (the deployer) can call it. The type must be Manufacturer, Supplier or Consumer. Each address can register once.
- `authenticateParticipant(id, type)`: the name and password arguments are removed. It returns true when `msg.sender` is that participant's wallet.
- `addProduct` must be sent from the manufacturer's wallet. It reverts instead of returning 0.
- `newOwner` must be sent from `_user1Id`'s wallet. It reverts instead of returning false.
- New: `admin`, `isRegistered(address)`, and the events `ParticipantAdded` and `ProductAdded`.
- `build/` artifacts are stale until you recompile.

**P1: modernize**
- [ ] Move to Hardhat (or Foundry) with `package.json`, `.gitignore`, and no committed `build/`
- [ ] Use an `enum` for roles, refactor `newOwner`, widen integer types, rename contract to `SupplyChain`
- [ ] Replace the custom token with OpenZeppelin `ERC20` and fix the supply decimals
- [ ] Write a full test suite (roles, transfers, provenance, failure cases, token)

**P2: features from the README roadmap**
- [ ] Integrate the token: pay on transfer or escrow on sale
- [ ] Front end (React + ethers/viem + wallet connect) for registering, adding products, transferring, and a provenance timeline
- [ ] Deploy to Sepolia and verify on Etherscan
- [ ] Rewrite the README: architecture, contract API, local setup, deployment
