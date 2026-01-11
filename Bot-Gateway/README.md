# Decentralized Robotics Service Marketplace

A blockchain-based peer-to-peer platform connecting robotics service providers with customers through secure escrow, transparent pricing, and automated payment settlement.

## Overview

This smart contract implements a complete marketplace for robotics services, featuring:

- Decentralized service provider registration and management
- Secure escrow-based payment system
- Bidirectional reputation and rating system
- Automated commission handling
- Complete booking lifecycle management

## Key Features

### Provider Management
- Service provider registration with business profiles
- Profile updates and availability controls
- Earnings tracking and performance metrics
- Reputation score aggregation across all services

### Service Listings
- Create and manage service offerings
- Categorized services with hourly pricing
- Availability status management
- Per-service performance tracking and ratings

### Booking System
- Customer booking with automatic escrow
- Multi-stage booking lifecycle (awaiting, confirmed, in-progress, completed, cancelled)
- Scheduled service start times
- Refund support for cancellations

### Payment Processing
- Automatic escrow of customer payments
- Platform fee calculation (2.5%)
- Automated payment release upon completion
- Earnings tracking for providers

### Reputation System
- Customer ratings for providers and services
- Provider ratings for customers
- Average rating calculations
- Review count tracking

## Service Categories

The platform supports five service categories:

- Household Services (category 100)
- Delivery and Logistics (category 200)
- Security and Patrol (category 300)
- Facility Maintenance (category 400)
- Entertainment and Events (category 500)

## Booking Lifecycle

1. **Awaiting Confirmation** - Customer creates booking, payment locked in escrow
2. **Confirmed** - Provider accepts the booking
3. **In Progress** - Provider starts service delivery
4. **Completed** - Provider finalizes service, payment released
5. **Cancelled** - Either party cancels, customer refunded (only before service starts)
6. **Under Dispute** - Reserved for dispute resolution

## Public Functions

### Provider Functions

**register-provider**
```clarity
(register-provider (name (string-ascii 50)) (bio (string-ascii 200)))
```
Register as a new service provider with business information.

**update-provider-info**
```clarity
(update-provider-info (name (string-ascii 50)) (bio (string-ascii 200)) (active bool))
```
Update provider profile and availability status.

**create-service**
```clarity
(create-service (service-name (string-ascii 100)) (service-info (string-ascii 300)) (service-category uint) (price-per-hour uint))
```
Create a new service listing in the marketplace.

**update-service**
```clarity
(update-service (service-id uint) (service-name (string-ascii 100)) (service-info (string-ascii 300)) (price-per-hour uint) (available bool))
```
Update existing service details and availability.

**accept-booking**
```clarity
(accept-booking (booking-id uint))
```
Accept a pending booking request.

**start-service**
```clarity
(start-service (booking-id uint))
```
Mark the start of service delivery.

**complete-service**
```clarity
(complete-service (booking-id uint))
```
Finalize service and trigger payment release.

### Customer Functions

**book-service**
```clarity
(book-service (service-id uint) (start-block uint) (hours uint))
```
Create a booking and lock payment in escrow.

**cancel-booking**
```clarity
(cancel-booking (booking-id uint))
```
Cancel a booking before service starts (available to both customer and provider).

### Rating Functions

**submit-rating**
```clarity
(submit-rating (booking-id uint) (rating uint) (is-customer-rating bool))
```
Submit a rating after service completion. Ratings range from 1 to 5.

### Administrative Functions

**withdraw-earnings**
```clarity
(withdraw-earnings (amount uint))
```
Withdraw accumulated platform fees (contract owner only).

## Read-Only Functions

**get-provider-profile**
```clarity
(get-provider-profile (provider principal))
```
Retrieve complete provider profile information.

**get-service-info**
```clarity
(get-service-info (service-id uint))
```
Retrieve service listing details.

**get-booking-info**
```clarity
(get-booking-info (booking-id uint))
```
Retrieve booking transaction record.

**get-provider-average-rating**
```clarity
(get-provider-average-rating (provider principal))
```
Calculate provider's average rating across all reviews.

**get-service-average-rating**
```clarity
(get-service-average-rating (service-id uint))
```
Calculate service's average rating.

**get-platform-balance**
```clarity
(get-platform-balance)
```
Get total platform earnings from commissions.

**get-escrow-amount**
```clarity
(get-escrow-amount (booking-id uint))
```
Get amount held in escrow for a booking.

**get-provider-service-total**
```clarity
(get-provider-service-total (provider principal))
```
Get total number of services created by a provider.

**is-registered-provider**
```clarity
(is-registered-provider (provider principal))
```
Check if an address is a registered provider.

**get-platform-stats**
```clarity
(get-platform-stats)
```
Get platform statistics and configuration.

## Error Codes

- `ERR-INVALID-PARAMETERS (u4000)` - Invalid input parameters
- `ERR-UNAUTHORIZED-ACCESS (u4001)` - Unauthorized operation
- `ERR-PROVIDER-ALREADY-EXISTS (u4002)` - Provider already registered
- `ERR-INSUFFICIENT-FUNDS (u4003)` - Insufficient funds for operation
- `ERR-RESOURCE-NOT-FOUND (u4004)` - Resource not found
- `ERR-SERVICE-UNAVAILABLE (u4005)` - Service not available
- `ERR-BOOKING-NOT-ACTIVE (u4006)` - Booking not active
- `ERR-INVALID-STATE-TRANSITION (u4007)` - Invalid state change
- `ERR-OPERATION-ALREADY-COMPLETED (u4008)` - Operation already completed
- `ERR-RATING-OUT-OF-BOUNDS (u4009)` - Rating not within 1-5 range

## Platform Economics

- Platform fee: 2.5% (250 basis points)
- Fees are automatically deducted from provider payments
- Contract owner can withdraw accumulated fees
- All payments processed in STX

## Usage Example

### Provider Flow
1. Register as provider: `register-provider`
2. Create service listing: `create-service`
3. Wait for bookings
4. Accept booking: `accept-booking`
5. Start service: `start-service`
6. Complete service: `complete-service`
7. Receive rating from customer

### Customer Flow
1. Browse available services
2. Book service with payment: `book-service`
3. Wait for provider confirmation
4. Service is delivered
5. Rate provider: `submit-rating`