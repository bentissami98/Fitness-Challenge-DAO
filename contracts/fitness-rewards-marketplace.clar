;; Fitness Achievement Rewards & Marketplace
;; Users earn FIT tokens for achievements and spend them in marketplace

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u400))
(define-constant ERR_INSUFFICIENT_TOKENS (err u401))
(define-constant ERR_ITEM_NOT_FOUND (err u402))
(define-constant ERR_ITEM_OUT_OF_STOCK (err u403))
(define-constant ERR_ALREADY_PURCHASED (err u404))
(define-constant ERR_INVALID_PRICE (err u405))

;; FIT token supply and distribution
(define-data-var total-fit-tokens uint u0)
(define-data-var tokens-distributed uint u0)
(define-data-var marketplace-revenue uint u0)

;; User FIT token balances
(define-map user-fit-tokens
  principal
  uint
)

;; Marketplace items (rewards, gear, premium features)
(define-map marketplace-items
  uint
  {
    name: (string-ascii 50),
    description: (string-ascii 150),
    category: (string-ascii 20),
    cost-tokens: uint,
    available-quantity: uint,
    total-sold: uint,
    is-active: bool,
    premium-feature: bool
  }
)

;; User purchases and owned items
(define-map user-purchases
  { user: principal, item-id: uint }
  {
    purchase-block: uint,
    tokens-spent: uint,
    quantity: uint,
    is-redeemed: bool
  }
)

;; Achievement token rewards mapping
(define-map achievement-rewards
  (string-ascii 30)
  uint
)

;; Award FIT tokens for achievements
(define-public (award-fitness-tokens (user principal) (achievement (string-ascii 30)) (multiplier uint))
  (let
    (
      (base-reward (default-to u10 (map-get? achievement-rewards achievement)))
      (bonus-tokens (* base-reward multiplier))
      (current-balance (default-to u0 (map-get? user-fit-tokens user)))
      (new-balance (+ current-balance bonus-tokens))
    )
    (asserts! (> bonus-tokens u0) ERR_INVALID_PRICE)
    
    ;; Update user balance
    (map-set user-fit-tokens user new-balance)
    
    ;; Update global stats
    (var-set tokens-distributed (+ (var-get tokens-distributed) bonus-tokens))
    (var-set total-fit-tokens (+ (var-get total-fit-tokens) bonus-tokens))
    
    (ok bonus-tokens)
  )
)

;; Purchase marketplace item with FIT tokens
(define-public (purchase-item (item-id uint) (quantity uint))
  (let
    (
      (item (unwrap! (map-get? marketplace-items item-id) ERR_ITEM_NOT_FOUND))
      (user-balance (default-to u0 (map-get? user-fit-tokens tx-sender)))
      (total-cost (* (get cost-tokens item) quantity))
    )
    (asserts! (get is-active item) ERR_ITEM_NOT_FOUND)
    (asserts! (>= (get available-quantity item) quantity) ERR_ITEM_OUT_OF_STOCK)
    (asserts! (>= user-balance total-cost) ERR_INSUFFICIENT_TOKENS)
    
    ;; Process purchase
    (map-set user-fit-tokens tx-sender (- user-balance total-cost))
    
    ;; Record purchase
    (map-set user-purchases { user: tx-sender, item-id: item-id }
      {
        purchase-block: stacks-block-height,
        tokens-spent: total-cost,
        quantity: quantity,
        is-redeemed: false
      }
    )
    
    ;; Update item statistics
    (map-set marketplace-items item-id
      (merge item {
        available-quantity: (- (get available-quantity item) quantity),
        total-sold: (+ (get total-sold item) quantity)
      })
    )
    
    ;; Update marketplace revenue
    (var-set marketplace-revenue (+ (var-get marketplace-revenue) total-cost))
    
    (ok total-cost)
  )
)

;; Add new marketplace item
(define-public (add-marketplace-item 
  (item-id uint)
  (name (string-ascii 50))
  (description (string-ascii 150))
  (category (string-ascii 20))
  (cost-tokens uint)
  (available-quantity uint)
  (premium-feature bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (> cost-tokens u0) ERR_INVALID_PRICE)
    
    (map-set marketplace-items item-id
      {
        name: name,
        description: description,
        category: category,
        cost-tokens: cost-tokens,
        available-quantity: available-quantity,
        total-sold: u0,
        is-active: true,
        premium-feature: premium-feature
      }
    )
    (ok true)
  )
)

;; Transfer FIT tokens between users
(define-public (transfer-tokens (recipient principal) (amount uint))
  (let
    (
      (sender-balance (default-to u0 (map-get? user-fit-tokens tx-sender)))
      (recipient-balance (default-to u0 (map-get? user-fit-tokens recipient)))
    )
    (asserts! (>= sender-balance amount) ERR_INSUFFICIENT_TOKENS)
    (asserts! (> amount u0) ERR_INVALID_PRICE)
    
    (map-set user-fit-tokens tx-sender (- sender-balance amount))
    (map-set user-fit-tokens recipient (+ recipient-balance amount))
    
    (ok amount)
  )
)

;; Read-only functions
(define-read-only (get-user-token-balance (user principal))
  (default-to u0 (map-get? user-fit-tokens user))
)

(define-read-only (get-marketplace-item (item-id uint))
  (map-get? marketplace-items item-id)
)

(define-read-only (get-user-purchase (user principal) (item-id uint))
  (map-get? user-purchases { user: user, item-id: item-id })
)

(define-read-only (get-total-fit-tokens)
  (var-get total-fit-tokens)
)

(define-read-only (get-marketplace-revenue)
  (var-get marketplace-revenue)
)
