# 🎨 Royalty-Enforced NFT Marketplace

A decentralized NFT marketplace built on Stacks blockchain that automatically enforces creator royalties on secondary sales! 💎

## ✨ Features

- 🖼️ **NFT Minting**: Create unique digital assets with custom metadata
- 👑 **Royalty Enforcement**: Automatic creator royalties (0-50%) on every sale
- 🛒 **Marketplace Trading**: List, buy, and sell NFTs seamlessly
- 💰 **Smart Fee Distribution**: Automatic royalty and marketplace fee splitting
- 🔄 **Secondary Sales**: Creators earn from every resale forever
- 🎁 **Gift Function**: Transfer NFTs without marketplace fees
- 📊 **Balance Management**: Deposit/withdraw STX for trading
- 🔥 **Burn Mechanism**: Permanently destroy NFTs if desired

## 🚀 Quick Start

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- [Stacks Wallet](https://www.hiro.so/wallet) for testing

### Installation

```bash
# Clone the project
git clone https://github.com/your-username/royalty-enforced-nft-marketplace
cd royalty-enforced-nft-marketplace

# Install dependencies
npm install

# Check contract syntax
clarinet check
```

## 📚 Usage Guide

### 🎨 Creating NFTs

```clarity
;; Mint an NFT with 5% royalty (500 basis points)
(contract-call? .royalty-enforced-nft-marketplace mint-nft 
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM 
  "https://example.com/metadata.json" 
  u500)
```

### 🏪 Listing for Sale

```clarity
;; List NFT #1 for 1000 microSTX
(contract-call? .royalty-enforced-nft-marketplace list-nft u1 u1000)
```

### 💸 Buying NFTs

```clarity
;; Purchase NFT #1 (royalties automatically distributed)
(contract-call? .royalty-enforced-nft-marketplace buy-nft u1)
```

### 💼 Managing Balance

```clarity
;; Deposit STX to marketplace balance
(contract-call? .royalty-enforced-nft-marketplace deposit-stx u5000)

;; Buy using marketplace balance
(contract-call? .royalty-enforced-nft-marketplace buy-nft-with-balance u1)

;; Withdraw remaining balance
(contract-call? .royalty-enforced-nft-marketplace withdraw-stx u2000)
```

## 🛠️ Core Functions

### Read-Only Functions

| Function | Description |
|----------|-------------|
| `get-token-info` | 📋 Get complete token information |
| `get-listing` | 🏷️ Check if token is listed for sale |
| `get-token-royalty` | 👑 View royalty settings |
| `get-marketplace-stats` | 📊 Overall marketplace statistics |
| `calculate-fees` | 🧮 Preview fees before purchase |

### Public Functions

| Function | Description |
|----------|-------------|
| `mint-nft` | 🎨 Create new NFT with royalty |
| `list-nft` | 🏪 Put NFT up for sale |
| `buy-nft` | 💳 Purchase NFT with STX |
| `transfer` | 📦 Direct transfer between users |
| `gift-nft` | 🎁 Gift NFT without fees |
| `burn-nft` | 🔥 Permanently destroy NFT |

## 💰 Fee Structure

- **Marketplace Fee**: 2.5% of sale price (configurable)
- **Creator Royalty**: 0-50% per NFT (set during minting)
- **Fee Distribution**: Automatic on every sale

### Example Sale Breakdown (1000 STX sale, 5% royalty)

- 💸 **Seller Receives**: 925 STX
- 👑 **Creator Royalty**: 50 STX (5%)
- 🏛️ **Marketplace Fee**: 25 STX (2.5%)

## 🧪 Testing

```bash
# Run all tests
clarinet test

# Check specific test
clarinet test tests/marketplace_test.ts
```

## 🏗️ Contract Architecture

```
📁 contracts/
└── royalty-enforced-nft-marketplace.clar  # Main contract

📁 tests/
└── marketplace_test.ts                     # Test suite

📄 Clarinet.toml                           # Project configuration
```

## 🔐 Security Features

- ✅ **Owner Verification**: Only NFT owners can list/transfer
- ✅ **Royalty Caps**: Maximum 50% royalty to prevent abuse
- ✅ **Balance Checks**: Sufficient funds validation
- ✅ **Emergency Controls**: Admin functions for safety

## 🌟 Advanced Features

### Batch Operations
```clarity
;; Mint multiple NFTs at once
(contract-call? .royalty-enforced-nft-marketplace batch-mint 
  (list 'ST1... 'ST2...) 
  (list "uri1" "uri2") 
  (list u500 u300))
```

### Offers System
```clarity
;; Make an offer on any NFT
(contract-call? .royalty-enforced-nft-marketplace make-offer u1 u800)

;; Accept an offer (as token owner)
(contract-call? .royalty-enforced-nft-marketplace accept-offer u1 'ST1... u800)
```

## 🚦 Error Codes

| Code | Description |
|------|-------------|
| `u100` | 🚫 Owner only operation |
| `u101` | 🚫 Not token owner |
| `u102` | 🚫 Listing already exists |
| `u103` | 🚫 Listing not found |
| `u104` | 💸 Insufficient funds |
| `u105` | ⚠️ Invalid royalty percentage |

## 🤝 Contributing

1. Fork the repository
2. Create feature branch (`git checkout -b feature/amazing-feature`)
3. Commit changes (`git commit -m 'Add amazing feature'`)
4. Push to branch (`git push origin feature/amazing-feature`)
5. Open Pull Request

## 📜 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 🔗 Links

- 📖 [Stacks Documentation](https://docs.stacks.co/)
- 🛠️ [Clarinet Documentation](https://github.com/hirosystems/clarinet)
- 💬 [Discord Community](https://discord.gg/stacks)

---

Built with ❤️ on Stacks blockchain | Empowering creators through enforced royalties! 🎨✨
