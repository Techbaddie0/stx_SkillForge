# stx_SkillForge

A decentralized work marketplace built on Stacks blockchain for secure freelance project management, payments, and dispute resolution.

## Features

- **Project Creation**: Employers create projects with escrowed payments
- **Secure Payments**: Automatic payment release upon project completion
- **Reputation System**: Freelancer ratings and credibility scoring
- **Dispute Resolution**: Built-in arbitration system for conflicts
- **Fee Management**: Configurable platform fees (default 2.5%)

## Core Functions

### Project Management
- `create-project` - Create new freelance project with escrowed payment
- `complete-project` - Mark project complete and release payment
- `request-arbitration` - Initiate dispute resolution process
- `resolve-arbitration` - Arbiter resolves payment disputes

### Reputation System
- `submit-feedback` - Rate freelancer performance (1-5 stars)
- `get-freelancer-record` - View freelancer stats and credibility

### Read-Only Queries
- `get-project` - Retrieve project details
- `get-project-count` - Total number of projects
- `is-project-ongoing` - Check project status

## Data Structures

### WorkProjects
- Employer/freelancer addresses
- Compensation amount and work description
- Project state (ongoing, finished, arbitration, settled)
- Optional arbiter for disputes

### FreelancerRecords
- Feedback scores and completion statistics
- Calculated credibility rating
- Project completion history

## Error Codes

- `u100` - Unauthorized access
- `u101` - Invalid project
- `u102` - Insufficient balance
- `u103` - Project already completed
- `u104` - Invalid rating/score
- `u105` - No arbiter assigned
- `u106` - Invalid input parameters
- `u107` - Self-assignment attempt

## Usage

Deploy the contract and interact through Stacks transactions. Platform fees are automatically deducted during project creation and held in escrow until completion or dispute resolution.

## Security

- Input validation on all parameters
- Escrow-based payment protection  
- Multi-party authorization requirements
- Prevents self-assignment of projects