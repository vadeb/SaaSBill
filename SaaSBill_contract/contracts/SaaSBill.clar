;; title: SaaSBill
;; version: 1.0.0
;; summary: A software-as-a-service invoicing protocol with metered usage tracking and overage calculations
;; description: This contract manages SaaS subscriptions, tracks usage metrics, and calculates charges including overages

;; constants
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-SUBSCRIPTION-NOT-FOUND (err u101))
(define-constant ERR-INVALID-PLAN (err u102))
(define-constant ERR-ALREADY-SUBSCRIBED (err u103))
(define-constant ERR-INSUFFICIENT-PAYMENT (err u104))
(define-constant ERR-INVALID-USAGE (err u105))
(define-constant ERR-BILLING-PERIOD-NOT-ENDED (err u106))

(define-constant CONTRACT-OWNER tx-sender)

;; data vars
(define-data-var next-plan-id uint u1)
(define-data-var next-subscription-id uint u1)

;; data maps

;; Service plans with pricing tiers
(define-map service-plans
  { plan-id: uint }
  {
    name: (string-ascii 50),
    base-price: uint,
    included-units: uint,
    overage-rate: uint,  ;; price per unit beyond included
    billing-cycle-days: uint,
    active: bool,
    creator: principal
  }
)

;; Active subscriptions
(define-map subscriptions
  { subscription-id: uint }
  {
    customer: principal,
    plan-id: uint,
    start-block: uint,
    last-billing-block: uint,
    total-paid: uint,
    active: bool
  }
)

;; Usage tracking per subscription
(define-map usage-records
  { subscription-id: uint, period-start: uint }
  {
    units-consumed: uint,
    last-updated: uint
  }
)

;; Customer subscription lookup
(define-map customer-subscriptions
  { customer: principal }
  { subscription-id: uint }
)

;; Billing history
(define-map billing-history
  { subscription-id: uint, period-start: uint }
  {
    base-charge: uint,
    overage-charge: uint,
    total-charge: uint,
    units-consumed: uint,
    paid: bool,
    payment-block: uint
  }
)

;; public functions

;; Create a new service plan
(define-public (create-plan
    (name (string-ascii 50))
    (base-price uint)
    (included-units uint)
    (overage-rate uint)
    (billing-cycle-days uint))
  (let
    (
      (plan-id (var-get next-plan-id))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> billing-cycle-days u0) ERR-INVALID-PLAN)

    (map-set service-plans
      { plan-id: plan-id }
      {
        name: name,
        base-price: base-price,
        included-units: included-units,
        overage-rate: overage-rate,
        billing-cycle-days: billing-cycle-days,
        active: true,
        creator: tx-sender
      }
    )

    (var-set next-plan-id (+ plan-id u1))
    (ok plan-id)
  )
)

;; Subscribe to a service plan
(define-public (subscribe (plan-id uint))
  (let
    (
      (subscription-id (var-get next-subscription-id))
      (plan (unwrap! (map-get? service-plans { plan-id: plan-id }) ERR-INVALID-PLAN))
      (existing-sub (map-get? customer-subscriptions { customer: tx-sender }))
    )
    (asserts! (is-none existing-sub) ERR-ALREADY-SUBSCRIBED)
    (asserts! (get active plan) ERR-INVALID-PLAN)

    (map-set subscriptions
      { subscription-id: subscription-id }
      {
        customer: tx-sender,
        plan-id: plan-id,
        start-block: stacks-block-height,
        last-billing-block: stacks-block-height,
        total-paid: u0,
        active: true
      }
    )

    (map-set customer-subscriptions
      { customer: tx-sender }
      { subscription-id: subscription-id }
    )

    ;; Initialize usage for current period
    (map-set usage-records
      { subscription-id: subscription-id, period-start: stacks-block-height }
      {
        units-consumed: u0,
        last-updated: stacks-block-height
      }
    )

    (var-set next-subscription-id (+ subscription-id u1))
    (ok subscription-id)
  )
)

;; Record usage for a subscription
(define-public (record-usage (subscription-id uint) (units uint))
  (let
    (
      (subscription (unwrap! (map-get? subscriptions { subscription-id: subscription-id }) ERR-SUBSCRIPTION-NOT-FOUND))
      (period-start (get last-billing-block subscription))
      (current-usage (default-to
        { units-consumed: u0, last-updated: stacks-block-height }
        (map-get? usage-records { subscription-id: subscription-id, period-start: period-start })
      ))
    )
    (asserts! (is-eq tx-sender (get customer subscription)) ERR-NOT-AUTHORIZED)
    (asserts! (get active subscription) ERR-SUBSCRIPTION-NOT-FOUND)
    (asserts! (> units u0) ERR-INVALID-USAGE)

    (map-set usage-records
      { subscription-id: subscription-id, period-start: period-start }
      {
        units-consumed: (+ (get units-consumed current-usage) units),
        last-updated: stacks-block-height
      }
    )

    (ok true)
  )
)

;; Calculate charges for current billing period
(define-public (calculate-charges (subscription-id uint))
  (let
    (
      (subscription (unwrap! (map-get? subscriptions { subscription-id: subscription-id }) ERR-SUBSCRIPTION-NOT-FOUND))
      (plan (unwrap! (map-get? service-plans { plan-id: (get plan-id subscription) }) ERR-INVALID-PLAN))
      (period-start (get last-billing-block subscription))
      (usage (default-to
        { units-consumed: u0, last-updated: stacks-block-height }
        (map-get? usage-records { subscription-id: subscription-id, period-start: period-start })
      ))
      (units-consumed (get units-consumed usage))
      (included-units (get included-units plan))
      (base-price (get base-price plan))
      (overage-rate (get overage-rate plan))
      (overage-units (if (> units-consumed included-units)
                        (- units-consumed included-units)
                        u0))
      (overage-charge (* overage-units overage-rate))
      (total-charge (+ base-price overage-charge))
    )
    (asserts! (get active subscription) ERR-SUBSCRIPTION-NOT-FOUND)

    (ok {
      base-charge: base-price,
      overage-charge: overage-charge,
      total-charge: total-charge,
      units-consumed: units-consumed,
      overage-units: overage-units
    })
  )
)

;; Process payment for billing period
(define-public (pay-invoice (subscription-id uint) (payment uint))
  (let
    (
      (subscription (unwrap! (map-get? subscriptions { subscription-id: subscription-id }) ERR-SUBSCRIPTION-NOT-FOUND))
      (charges (unwrap! (calculate-charges subscription-id) ERR-INVALID-PLAN))
      (period-start (get last-billing-block subscription))
      (usage (default-to
        { units-consumed: u0, last-updated: stacks-block-height }
        (map-get? usage-records { subscription-id: subscription-id, period-start: period-start })
      ))
    )
    (asserts! (is-eq tx-sender (get customer subscription)) ERR-NOT-AUTHORIZED)
    (asserts! (>= payment (get total-charge charges)) ERR-INSUFFICIENT-PAYMENT)

    ;; Record billing history
    (map-set billing-history
      { subscription-id: subscription-id, period-start: period-start }
      {
        base-charge: (get base-charge charges),
        overage-charge: (get overage-charge charges),
        total-charge: (get total-charge charges),
        units-consumed: (get units-consumed usage),
        paid: true,
        payment-block: stacks-block-height
      }
    )

    ;; Update subscription for new billing period
    (map-set subscriptions
      { subscription-id: subscription-id }
      (merge subscription {
        last-billing-block: stacks-block-height,
        total-paid: (+ (get total-paid subscription) payment)
      })
    )

    ;; Initialize usage for new period
    (map-set usage-records
      { subscription-id: subscription-id, period-start: stacks-block-height }
      {
        units-consumed: u0,
        last-updated: stacks-block-height
      }
    )

    (ok true)
  )
)

;; Cancel subscription
(define-public (cancel-subscription (subscription-id uint))
  (let
    (
      (subscription (unwrap! (map-get? subscriptions { subscription-id: subscription-id }) ERR-SUBSCRIPTION-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get customer subscription)) ERR-NOT-AUTHORIZED)

    (map-set subscriptions
      { subscription-id: subscription-id }
      (merge subscription { active: false })
    )

    (map-delete customer-subscriptions { customer: tx-sender })

    (ok true)
  )
)

;; Update plan status
(define-public (toggle-plan-status (plan-id uint))
  (let
    (
      (plan (unwrap! (map-get? service-plans { plan-id: plan-id }) ERR-INVALID-PLAN))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (map-set service-plans
      { plan-id: plan-id }
      (merge plan { active: (not (get active plan)) })
    )

    (ok true)
  )
)

;; read only functions

;; Get plan details
(define-read-only (get-plan (plan-id uint))
  (ok (map-get? service-plans { plan-id: plan-id }))
)

;; Get subscription details
(define-read-only (get-subscription (subscription-id uint))
  (ok (map-get? subscriptions { subscription-id: subscription-id }))
)

;; Get customer's active subscription
(define-read-only (get-customer-subscription (customer principal))
  (match (map-get? customer-subscriptions { customer: customer })
    customer-sub (ok (some customer-sub))
    (ok none)
  )
)

;; Get usage for current period
(define-read-only (get-current-usage (subscription-id uint))
  (match (map-get? subscriptions { subscription-id: subscription-id })
    subscription
      (ok (map-get? usage-records
        {
          subscription-id: subscription-id,
          period-start: (get last-billing-block subscription)
        }))
    (ok none)
  )
)

;; Get billing history for a period
(define-read-only (get-billing-record (subscription-id uint) (period-start uint))
  (ok (map-get? billing-history { subscription-id: subscription-id, period-start: period-start }))
)

;; Get next plan ID
(define-read-only (get-next-plan-id)
  (ok (var-get next-plan-id))
)

;; Get next subscription ID
(define-read-only (get-next-subscription-id)
  (ok (var-get next-subscription-id))
)
