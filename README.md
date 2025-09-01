# 🏃‍♂️ Fitmint - Fitness Challenge DAO

> Complete milestones to unlock token rewards through decentralized fitness challenges

## 🌟 Overview

Fitmint is a decentralized fitness challenge platform built on Stacks blockchain. Users can create fitness challenges, join existing ones by staking STX tokens, complete milestones with proof verification, and earn rewards for their achievements.

## ✨ Features

- 🎯 **Create Challenges**: Set up custom fitness challenges with stakes and rewards
- 💪 **Join Challenges**: Participate by staking STX tokens
- 🏆 **Complete Milestones**: Submit proof of fitness achievements
- ✅ **Verification System**: Challenge creators verify milestone completions
- 💰 **Earn Rewards**: Claim STX rewards for verified milestones
- 📊 **User Statistics**: Track your fitness journey and earnings

## 🚀 Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Stacks wallet with STX tokens

### Installation

1. Clone the repository
2. Navigate to the project directory
3. Run `clarinet check` to verify the contract

## 📖 Usage

### Creating a Challenge

```clarity
(contract-call? .Fitmint create-challenge 
  "30-Day Running Challenge" 
  "Run 5km daily for 30 days"
  u1000000  ;; 1 STX stake
  u4320     ;; 30 days in blocks
  u50)      ;; max 50 participants
```

### Adding Milestones

```clarity
(contract-call? .Fitmint add-milestone 
  u1        ;; challenge-id
  u1        ;; milestone-id
  "Complete Week 1"
  u500000)  ;; 0.5 STX reward
```

### Joining a Challenge

```clarity
(contract-call? .Fitmint join-challenge u1)
```

### Completing Milestones

```clarity
(contract-call? .Fitmint complete-milestone 
  u1                    ;; challenge-id
  u1                    ;; milestone-id
  0x1234567890abcdef)   ;; proof-hash
```

### Claiming Rewards

```clarity
(contract-call? .Fitmint claim-milestone-reward u1 u1)
```

## 🔍 Read-Only Functions

- `get-challenge` - Get challenge details
- `get-challenge-participant` - Get participant info
- `get-milestone` - Get milestone details
- `get-milestone-completion` - Get completion status
- `get-user-stats` - Get user statistics
- `get-total-challenges` - Get total number of challenges
- `is-challenge-active` - Check if challenge is active

## 🏗️ Contract Architecture

### Data Structures

- **Challenges**: Store challenge metadata, stakes, and participant limits
- **Participants**: Track user participation and progress
- **Milestones**: Define achievement goals and rewards
- **Completions**: Record milestone achievements with proof
- **User Stats**: Aggregate user performance data

### Key Functions

1. **Challenge Management**: Create, join, and end challenges
2. **Milestone System**: Add milestones and track completions
3. **Verification**: Proof submission and verification workflow
4. **Rewards**: Automated reward distribution for verified achievements
5. **Statistics**: Comprehensive user and platform analytics

## 💡 Use Cases

- 🏃‍♀️ **Running Clubs**: Create distance or consistency challenges
- 🏋️‍♂️ **Gym Communities**: Set strength or attendance goals
- 🧘‍♀️ **Wellness Groups**: Meditation or yoga streaks
- 🚴‍♂️ **Cycling Teams**: Route completion challenges
- 🏊‍♀️ **Swimming Leagues**: Lap count or technique milestones

## 🔒 Security Features

- Stake-based participation to prevent spam
- Proof verification system for milestone completion
- Creator-controlled verification process
- Automated reward distribution
- Comprehensive error handling

## 🛠️ Development

### Testing

```bash
clarinet test
```

### Deployment

```bash
clarinet deploy --testnet
```

## 📈 Roadmap

- [ ] Mobile app integration
- [ ] NFT badges for achievements
- [ ] Team challenges
- [ ] Integration with fitness trackers
- [ ] Governance token for DAO decisions

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests
5. Submit a pull request

## 📄 License

MIT License - see LICENSE file for details

## 🔗 Links

- [Stacks Documentation](https://docs.stacks.co/)
- [Clarity Language Reference](https://docs.stacks.co/clarity/)
- [Clarinet Documentation](https://github.com/hirosystems/clarinet)

---

**Ready to get fit and earn rewards? Join Fitmint today! 💪🚀**

