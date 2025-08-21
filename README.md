# 📚 Collaborative Storytelling Game

A decentralized storytelling platform where players submit story chapters and a DAO votes on what becomes canon. Built on Stacks blockchain with Clarity smart contracts.

## 🎮 How It Works

1. **Create Stories** 📝 - Any player can create an initial story
2. **Submit Chapters** ✍️ - Players write continuation chapters for existing stories  
3. **DAO Voting** 🗳️ - Community votes on submitted chapters
4. **Canon Formation** ⭐ - Approved chapters become part of the official story canon
5. **Reputation System** 🏆 - Authors gain reputation points for approved contributions

## 🚀 Contract Functions

### Story Management
- `create-story(title, content)` - Create a new story foundation
- `get-story(id)` - Retrieve a story by ID
- `get-current-story-id()` - Get the latest story ID

### Chapter Submission & Voting
- `submit-chapter(story-id, title, content)` - Submit a new chapter for voting
- `vote-chapter(chapter-id, vote-for)` - Vote for/against a chapter (true/false)
- `get-chapter(id)` - Get chapter details
- `get-chapter-with-votes(id)` - Get chapter with vote statistics

### User & Reputation
- `get-user-reputation(user)` - Check a user's reputation score
- `has-voted(chapter-id, voter)` - Check if user already voted on a chapter

### Admin Functions
- `set-min-votes(amount)` - Set minimum votes required for chapter approval

## 📊 Reputation System

| Action | Reputation Points |
|--------|------------------|
| ✅ Create Story | +5 points |
| 🌟 Approved Chapter | +10 points |

## 🎯 Chapter Status Flow

```
Pending ➡️ Voting ➡️ Approved/Rejected ➡️ Canon (if approved)
```

## 🔧 Usage Example

```clarity
;; Create a story
(contract-call? .collaborative-storytelling create-story "The Magic Forest" "Once upon a time...")

;; Submit a chapter
(contract-call? .collaborative-storytelling submit-chapter u1 "Chapter 2" "The hero ventured deeper...")

;; Vote on a chapter
(contract-call? .collaborative-storytelling vote-chapter u1 true)
```

## 📋 Configuration

- **Default minimum votes**: 3 votes required for chapter approval
- **Voting period**: No time limit (votes counted until minimum reached)
- **Status types**: "pending", "approved", "rejected"

## 🏗️ Development

This contract uses:
- Clarity smart contract language
- Stacks blockchain
- Clarinet development framework

### Testing
```bash
clarinet test
```

### Deployment
```bash
clarinet deploy
```

## 🌟 Features

- ✅ Decentralized story creation
- ✅ Democratic chapter approval
- ✅ Reputation-based incentives  
- ✅ Anti-double-voting protection
- ✅ Transparent vote counting
- ✅ Permanent story canon storage

---

*Built with ❤️ for the decentralized storytelling community*
