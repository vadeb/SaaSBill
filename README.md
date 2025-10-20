# SaaSBill

A software-as-a-service invoicing protocol built on the Stacks blockchain with metered usage tracking and overage calculations. SaaSBill enables service providers to create flexible subscription plans, track customer usage, and automatically calculate charges including overages.

## Features

- **Flexible Service Plans**: Create customizable subscription plans with base pricing, included usage units, and overage rates
- **Usage Metering**: Track consumption of service units per subscription in real-time
- **Automated Billing Calculations**: Automatic calculation of base charges and overage fees based on actual usage
- **Subscription Management**: Complete subscription lifecycle management from creation to cancellation
- **Billing History**: Comprehensive payment tracking and historical billing records
- **Multi-period Support**: Configurable billing cycles with period-based usage tracking
- **Customer Lookup**: Efficient customer-to-subscription mapping for quick access
- **Plan Activation Control**: Enable or disable service plans as needed

## Technical Specifications

### Blockchain Platform
- **Network**: Stacks
- **Language**: Clarity
- **Clarity Version**: 3
- **Epoch**: Latest

### Contract Architecture

**Data Structures:**
- **service-plans**: Stores plan configurations including pricing, units, and billing cycles
- **subscriptions**: Tracks active customer subscriptions and payment history
- **usage-records**: Records consumption metrics per billing period
- **customer-subscriptions**: Maps customers to their active subscriptions
- **billing-history**: Archives completed billing periods with payment details

**Error Codes:**
- `ERR-NOT-AUTHORIZED (u100)`: Unauthorized access attempt
- `ERR-SUBSCRIPTION-NOT-FOUND (u101)`: Invalid or non-existent subscription
- `ERR-INVALID-PLAN (u102)`: Invalid or inactive service plan
- `ERR-ALREADY-SUBSCRIBED (u103)`: Customer already has active subscription
- `ERR-INSUFFICIENT-PAYMENT (u104)`: Payment amount below required total
- `ERR-INVALID-USAGE (u105)`: Invalid usage value provided
- `ERR-BILLING-PERIOD-NOT-ENDED (u106)`: Billing period still active

## Installation

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) (v1.0 or higher)
- [Node.js](https://nodejs.org/) (v14 or higher)

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd SaaSBill
```

2. Navigate to the contract directory:
```bash
cd SaaSBill_contract
```

3. Install dependencies:
```bash
npm install
```

4. Verify contract syntax:
```bash
clarinet check
```

5. Run tests (if available):
```bash
clarinet test
```

## Usage Examples

### Creating a Service Plan

Only the contract owner can create service plans:

```clarity
;; Create a basic SaaS plan with 1000 included units
(contract-call? .SaaSBill create-plan
    "Basic Plan"           ;; plan name
    u100000000             ;; base price (in microSTX)
    u1000                  ;; included units
    u50000                 ;; overage rate per unit (in microSTX)
    u30                    ;; billing cycle in days
)
;; Returns: (ok u1) - the plan ID
```

### Subscribing to a Plan

Customers can subscribe to active plans:

```clarity
;; Subscribe to plan ID 1
(contract-call? .SaaSBill subscribe u1)
;; Returns: (ok u1) - the subscription ID
```

### Recording Usage

Customers record their service usage:

```clarity
;; Record 150 units of usage for subscription ID 1
(contract-call? .SaaSBill record-usage u1 u150)
;; Returns: (ok true)
```

### Calculating Charges

Calculate total charges for current billing period:

```clarity
;; Calculate charges for subscription ID 1
(contract-call? .SaaSBill calculate-charges u1)
;; Returns:
;; (ok {
;;   base-charge: u100000000,
;;   overage-charge: u0,
;;   total-charge: u100000000,
;;   units-consumed: u150,
;;   overage-units: u0
;; })
```

### Paying an Invoice

Pay for the current billing period:

```clarity
;; Pay invoice for subscription ID 1
(contract-call? .SaaSBill pay-invoice u1 u100000000)
;; Returns: (ok true)
;; Note: Payment must be >= total-charge from calculate-charges
```

### Viewing Subscription Details

Query subscription information:

```clarity
;; Get subscription details
(contract-call? .SaaSBill get-subscription u1)

;; Get customer's active subscription
(contract-call? .SaaSBill get-customer-subscription 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; Get current usage
(contract-call? .SaaSBill get-current-usage u1)
```

### Canceling a Subscription

Customers can cancel their subscriptions:

```clarity
;; Cancel subscription ID 1
(contract-call? .SaaSBill cancel-subscription u1)
;; Returns: (ok true)
```

## Contract Functions Documentation

### Public Functions

#### `create-plan`
Creates a new service plan (contract owner only).

**Parameters:**
- `name` (string-ascii 50): Plan name
- `base-price` (uint): Base subscription price
- `included-units` (uint): Units included in base price
- `overage-rate` (uint): Price per unit beyond included units
- `billing-cycle-days` (uint): Length of billing cycle

**Returns:** `(ok plan-id)` or error

**Authorization:** Contract owner only

---

#### `subscribe`
Subscribe to a service plan.

**Parameters:**
- `plan-id` (uint): ID of the plan to subscribe to

**Returns:** `(ok subscription-id)` or error

**Constraints:**
- Plan must be active
- Customer cannot have existing active subscription

---

#### `record-usage`
Record usage units for a subscription.

**Parameters:**
- `subscription-id` (uint): Subscription identifier
- `units` (uint): Number of units consumed

**Returns:** `(ok true)` or error

**Authorization:** Subscription customer only

**Constraints:**
- Subscription must be active
- Units must be greater than 0

---

#### `calculate-charges`
Calculate charges for current billing period.

**Parameters:**
- `subscription-id` (uint): Subscription identifier

**Returns:**
```clarity
(ok {
  base-charge: uint,
  overage-charge: uint,
  total-charge: uint,
  units-consumed: uint,
  overage-units: uint
})
```

**Calculation Logic:**
- Base charge = plan's base-price
- Overage units = max(0, units-consumed - included-units)
- Overage charge = overage-units * overage-rate
- Total charge = base-charge + overage-charge

---

#### `pay-invoice`
Process payment for current billing period.

**Parameters:**
- `subscription-id` (uint): Subscription identifier
- `payment` (uint): Payment amount

**Returns:** `(ok true)` or error

**Authorization:** Subscription customer only

**Effects:**
- Records billing history
- Updates subscription billing block
- Initializes new usage period
- Updates total paid amount

**Constraints:**
- Payment must be >= calculated total charge

---

#### `cancel-subscription`
Cancel an active subscription.

**Parameters:**
- `subscription-id` (uint): Subscription identifier

**Returns:** `(ok true)` or error

**Authorization:** Subscription customer only

**Effects:**
- Marks subscription as inactive
- Removes customer subscription mapping

---

#### `toggle-plan-status`
Activate or deactivate a service plan.

**Parameters:**
- `plan-id` (uint): Plan identifier

**Returns:** `(ok true)` or error

**Authorization:** Contract owner only

---

### Read-Only Functions

#### `get-plan`
Retrieve service plan details.

**Parameters:**
- `plan-id` (uint): Plan identifier

**Returns:** `(ok (some plan-data))` or `(ok none)`

---

#### `get-subscription`
Retrieve subscription details.

**Parameters:**
- `subscription-id` (uint): Subscription identifier

**Returns:** `(ok (some subscription-data))` or `(ok none)`

---

#### `get-customer-subscription`
Get a customer's active subscription.

**Parameters:**
- `customer` (principal): Customer principal

**Returns:** `(ok (some {subscription-id}))` or `(ok none)`

---

#### `get-current-usage`
Get usage for current billing period.

**Parameters:**
- `subscription-id` (uint): Subscription identifier

**Returns:** `(ok (some {units-consumed, last-updated}))` or `(ok none)`

---

#### `get-billing-record`
Retrieve billing history for a specific period.

**Parameters:**
- `subscription-id` (uint): Subscription identifier
- `period-start` (uint): Period start block

**Returns:** `(ok (some billing-data))` or `(ok none)`

---

#### `get-next-plan-id`
Get the next available plan ID.

**Returns:** `(ok uint)`

---

#### `get-next-subscription-id`
Get the next available subscription ID.

**Returns:** `(ok uint)`

## Deployment Guide

### Local Development

1. Start Clarinet console:
```bash
clarinet console
```

2. Deploy contract in console:
```clarity
(contract-call? .SaaSBill create-plan "Starter Plan" u50000000 u500 u100000 u30)
```

### Testnet Deployment

1. Configure your testnet account in `Clarinet.toml` settings

2. Deploy to testnet:
```bash
clarinet deploy --testnet
```

3. Verify deployment:
```bash
clarinet console --testnet
```

### Mainnet Deployment

1. Ensure thorough testing on testnet

2. Configure mainnet deployment settings:
```bash
clarinet deploy --mainnet
```

3. Verify contract address and functionality post-deployment

### Post-Deployment Steps

1. Create initial service plans using the contract owner account
2. Test subscription flow with test accounts
3. Verify usage tracking and charge calculations
4. Monitor billing period transitions
5. Test payment processing and history recording

## Security Notes

### Access Control
- **Contract Owner Privileges**: Only the contract owner can create plans and toggle plan status
- **Customer Authorization**: Customers can only record usage, pay invoices, and cancel their own subscriptions
- **Subscription Validation**: All operations validate subscription existence and active status

### Important Considerations

1. **Payment Handling**: The contract calculates charges but does not handle actual STX transfers. Integration with payment transfer mechanisms is required for production use.

2. **Billing Period Management**: Customers are responsible for tracking billing cycles based on block heights. Consider implementing off-chain notifications.

3. **One Subscription Limit**: Each customer can only have one active subscription at a time. Cancel existing subscription before subscribing to a different plan.

4. **Usage Recording**: Customers must proactively record their usage. Consider implementing automated usage tracking in your application layer.

5. **Overage Calculations**: Overages are calculated linearly based on the overage rate. Review pricing model carefully for your use case.

6. **Block Height Dependencies**: Billing periods use Stacks block heights. Approximate 1 block = 10 minutes for time-based planning.

7. **Data Persistence**: Billing history is permanently stored on-chain. Historical data remains accessible even after subscription cancellation.

8. **Plan Modifications**: Plans cannot be modified after creation. Deactivate old plans and create new ones for pricing changes.

### Best Practices

- **Test Thoroughly**: Use testnet extensively before mainnet deployment
- **Validate Inputs**: Always check function return values for errors
- **Monitor Usage**: Implement off-chain monitoring for usage patterns
- **Audit Regularly**: Review billing calculations and payment records
- **Customer Communication**: Clearly communicate billing cycle timing and overage policies
- **Error Handling**: Implement robust error handling in your integration layer
- **Backup Data**: Keep off-chain backups of critical subscription and billing data

### Audit Recommendations

Before production deployment:
- Conduct a professional security audit
- Test all edge cases (zero usage, maximum overages, etc.)
- Verify arithmetic operations cannot overflow
- Review authorization checks in all functions
- Test subscription lifecycle thoroughly
- Validate billing calculations with various scenarios

## License

Review the license file in the repository for licensing information.

## Contributing

Contributions are welcome. Please submit pull requests with:
- Clear description of changes
- Test coverage for new features
- Documentation updates
- Adherence to Clarity best practices

## Support

For issues, questions, or feature requests, please open an issue in the repository.
