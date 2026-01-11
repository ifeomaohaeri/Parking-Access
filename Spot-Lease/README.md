# Blockchain Parking Space Marketplace

A decentralized platform built on the Stacks blockchain that enables peer-to-peer parking space sharing with automated payments, real-time availability tracking, reservation management, and comprehensive analytics.

## Overview

This smart contract provides a trustless marketplace where parking space owners can list their spots and users can reserve and pay for parking in a fully decentralized manner. The platform handles payments, tracks occupancy, manages reservations, and maintains reputation scores for users.

## Key Features

### For Space Owners
- Register parking spaces with custom pricing
- Support for multiple space types (standard, accessible, EV charging, premium)
- Update pricing and availability settings
- Automatic revenue distribution (90% to owner, 10% platform fee)
- Track performance metrics including session count, revenue, and average duration

### For Users
- Browse available parking spaces
- Make advance reservations
- Real-time check-in and check-out
- Wallet-based payment system
- Reputation tracking based on parking behavior
- Refund eligibility for canceled reservations (80% if canceled before start time)

### Platform Features
- Automated payment processing
- Penalty system for overstays or insufficient balance
- Emergency space release functionality
- Comprehensive analytics and statistics
- Administrative controls for pricing and system parameters

## Space Types

The contract supports four parking space categories:

- **Standard** (type 1): Regular parking spaces
- **Accessible** (type 2): Handicap-accessible spaces
- **EV Charging** (type 3): Spaces with electric vehicle charging
- **Premium** (type 4): Premium or VIP parking spaces

## Core Functions

### Space Management

**register-space**
```clarity
(register-space (location (string-ascii 100)) (space-type uint) (hourly-rate uint))
```
Register a new parking space with location, type, and hourly rate.

**update-space-settings**
```clarity
(update-space-settings (space-id uint) (new-rate uint) (is-enabled bool))
```
Update pricing and enable/disable availability for owned spaces.

### Wallet Operations

**deposit-funds**
```clarity
(deposit-funds (amount uint))
```
Add STX tokens to your platform wallet for parking payments.

**withdraw-funds**
```clarity
(withdraw-funds (amount uint))
```
Withdraw available balance from your platform wallet.

### Reservation System

**book-space**
```clarity
(book-space (space-id uint) (start-time uint) (duration uint))
```
Create an advance reservation by paying upfront. Maximum duration is configurable (default 86400 blocks).

**cancel-booking**
```clarity
(cancel-booking (booking-id uint))
```
Cancel a reservation. Receives 80% refund if canceled before start time.

### Parking Sessions

**check-in**
```clarity
(check-in (space-id uint))
```
Start a parking session. Can be used with or without a reservation.

**check-out**
```clarity
(check-out (space-id uint))
```
End a parking session and process payment. Calculates total cost based on duration and applies penalties if balance is insufficient.

### Read-Only Functions

**get-space-info**
```clarity
(get-space-info (space-id uint))
```
Retrieve detailed information about a parking space.

**get-reservation-info**
```clarity
(get-reservation-info (booking-id uint))
```
Get reservation details including customer, timing, and payment status.

**get-wallet-balance**
```clarity
(get-wallet-balance (account principal))
```
Check current wallet balance for any account.

**get-user-statistics**
```clarity
(get-user-statistics (account principal))
```
View user metrics including total sessions, spending, penalties, and reputation score.

**get-space-analytics**
```clarity
(get-space-analytics (space-id uint))
```
Access performance data for a parking space.

**compute-cost**
```clarity
(compute-cost (space-id uint) (duration uint))
```
Calculate parking cost for a given duration at a specific space.

**is-space-available**
```clarity
(is-space-available (space-id uint) (start-time uint) (end-time uint))
```
Check if a space is available for a requested timeframe.

## Payment Structure

### Revenue Distribution
- 90% goes to the space owner
- 10% retained as platform fee

### Penalty System
When users have insufficient balance or overstay:
- Penalty calculated based on penalty rate per hour
- Applied to unpaid portion of parking cost
- Affects user reputation score

### Reputation System
- Users start with a reputation score of 100
- Score increases by 5% for penalty-free sessions (capped at 200)
- Score decreases by 5% when penalties are applied
- Can be used for implementing tiered pricing or access in future updates

## Administrative Functions

**force-release**
```clarity
(force-release (space-id uint))
```
Emergency function to release an occupied space. Admin only.

**set-pricing**
```clarity
(set-pricing (new-base-rate uint) (new-penalty-rate uint))
```
Update platform-wide base rates and penalty rates. Admin only.

**set-max-reservation**
```clarity
(set-max-reservation (max-hours uint))
```
Configure maximum allowed reservation duration. Admin only.

## Error Codes

- `u100`: Unauthorized access
- `u101`: Spot not found
- `u102`: Spot occupied
- `u103`: Spot available (when should be occupied)
- `u104`: Invalid amount
- `u105`: Reservation already exists
- `u106`: Reservation not found
- `u107`: Reservation expired
- `u108`: Insufficient balance
- `u109`: Invalid timestamp
- `u110`: Spot disabled
- `u111`: Already checked out
- `u112`: Invalid category
- `u113`: Invalid parameters

## Data Structures

### Space Record
- Owner principal
- Location (up to 100 ASCII characters)
- Space type identifier
- Hourly rate
- Occupancy status
- Active/inactive flag
- Current occupant (if any)
- Check-in timestamp
- Associated reservation ID

### Reservation Record
- Customer principal
- Space identifier
- Start and end times
- Amount paid
- Active status
- Usage status

### User Statistics
- Total completed sessions
- Total amount spent
- Total penalties incurred
- Reputation score

### Space Statistics
- Number of sessions hosted
- Total revenue earned
- Average session duration
- Last maintenance timestamp

## Usage Example

1. **Space Owner**: Register a parking space
   ```clarity
   (register-space "123 Main St, Downtown" u1 u1500000)
   ```

2. **User**: Deposit funds
   ```clarity
   (deposit-funds u10000000)
   ```

3. **User**: Book a space
   ```clarity
   (book-space u1 u1000 u7200)
   ```

4. **User**: Check in when arriving
   ```clarity
   (check-in u1)
   ```

5. **User**: Check out when leaving
   ```clarity
   (check-out u1)
   ```

## Security Considerations

- All fund transfers are atomic and validated
- Space ownership is verified before modifications
- Reservation validity is checked at check-in
- Balance requirements are enforced before operations
- Administrative functions restricted to contract deployer
- Input validation on all parameters