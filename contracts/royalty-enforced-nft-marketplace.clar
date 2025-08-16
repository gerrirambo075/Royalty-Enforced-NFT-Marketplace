(define-non-fungible-token marketplace-nft uint)

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-token-owner (err u101))
(define-constant err-listing-exists (err u102))
(define-constant err-listing-not-found (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-invalid-royalty (err u105))
(define-constant err-token-not-found (err u106))
(define-constant err-same-seller-buyer (err u107))
(define-constant err-invalid-price (err u108))

(define-data-var next-token-id uint u1)
(define-data-var marketplace-fee-percent uint u250)

(define-map token-uri uint (string-ascii 256))
(define-map token-royalty uint {creator: principal, royalty-percent: uint})
(define-map token-listings uint {seller: principal, price: uint, active: bool})
(define-map user-balances principal uint)

(define-read-only (get-last-token-id)
  (- (var-get next-token-id) u1)
)

(define-read-only (get-token-uri (token-id uint))
  (ok (map-get? token-uri token-id))
)

(define-read-only (get-owner (token-id uint))
  (ok (nft-get-owner? marketplace-nft token-id))
)

(define-read-only (get-token-royalty (token-id uint))
  (ok (map-get? token-royalty token-id))
)

(define-read-only (get-listing (token-id uint))
  (ok (map-get? token-listings token-id))
)

(define-read-only (get-marketplace-fee)
  (ok (var-get marketplace-fee-percent))
)

(define-read-only (get-user-balance (user principal))
  (default-to u0 (map-get? user-balances user))
)

(define-public (mint-nft (to principal) (uri (string-ascii 256)) (royalty-percent uint))
  (let ((token-id (var-get next-token-id)))
    (asserts! (>= royalty-percent u0) err-invalid-royalty)
    (asserts! (<= royalty-percent u5000) err-invalid-royalty)
    (try! (nft-mint? marketplace-nft token-id to))
    (map-set token-uri token-id uri)
    (map-set token-royalty token-id {creator: to, royalty-percent: royalty-percent})
    (var-set next-token-id (+ token-id u1))
    (ok token-id)
  )
)

(define-public (transfer (token-id uint) (sender principal) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender sender) err-not-token-owner)
    (asserts! (is-eq (some sender) (nft-get-owner? marketplace-nft token-id)) err-not-token-owner)
    (try! (nft-transfer? marketplace-nft token-id sender recipient))
    (ok true)
  )
)

(define-public (list-nft (token-id uint) (price uint))
  (let ((owner (unwrap! (nft-get-owner? marketplace-nft token-id) err-token-not-found)))
    (asserts! (is-eq tx-sender owner) err-not-token-owner)
    (asserts! (> price u0) err-invalid-price)
    (asserts! (is-none (map-get? token-listings token-id)) err-listing-exists)
    (map-set token-listings token-id {seller: tx-sender, price: price, active: true})
    (ok true)
  )
)

(define-public (unlist-nft (token-id uint))
  (let ((listing (unwrap! (map-get? token-listings token-id) err-listing-not-found)))
    (asserts! (is-eq tx-sender (get seller listing)) err-not-token-owner)
    (map-delete token-listings token-id)
    (ok true)
  )
)

(define-public (update-listing-price (token-id uint) (new-price uint))
  (let ((listing (unwrap! (map-get? token-listings token-id) err-listing-not-found)))
    (asserts! (is-eq tx-sender (get seller listing)) err-not-token-owner)
    (asserts! (> new-price u0) err-invalid-price)
    (map-set token-listings token-id (merge listing {price: new-price}))
    (ok true)
  )
)

(define-public (buy-nft (token-id uint))
  (let (
    (listing (unwrap! (map-get? token-listings token-id) err-listing-not-found))
    (price (get price listing))
    (seller (get seller listing))
    (royalty-info (unwrap! (map-get? token-royalty token-id) err-token-not-found))
    (creator (get creator royalty-info))
    (royalty-percent (get royalty-percent royalty-info))
    (marketplace-fee (var-get marketplace-fee-percent))
    (royalty-amount (/ (* price royalty-percent) u10000))
    (marketplace-fee-amount (/ (* price marketplace-fee) u10000))
    (seller-amount (- price (+ royalty-amount marketplace-fee-amount)))
  )
    (asserts! (not (is-eq tx-sender seller)) err-same-seller-buyer)
    (asserts! (get active listing) err-listing-not-found)
    (asserts! (>= (stx-get-balance tx-sender) price) err-insufficient-funds)
    
    (try! (stx-transfer? seller-amount tx-sender seller))
    (if (> royalty-amount u0)
      (try! (stx-transfer? royalty-amount tx-sender creator))
      true
    )
    (if (> marketplace-fee-amount u0)
      (try! (stx-transfer? marketplace-fee-amount tx-sender contract-owner))
      true
    )
    
    (try! (nft-transfer? marketplace-nft token-id seller tx-sender))
    (map-delete token-listings token-id)
    (ok true)
  )
)

(define-public (deposit-stx (amount uint))
  (begin
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set user-balances tx-sender 
      (+ (get-user-balance tx-sender) amount))
    (ok true)
  )
)

(define-public (withdraw-stx (amount uint))
  (let ((balance (get-user-balance tx-sender)))
    (asserts! (>= balance amount) err-insufficient-funds)
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    (map-set user-balances tx-sender (- balance amount))
    (ok true)
  )
)

(define-public (buy-nft-with-balance (token-id uint))
  (let (
    (listing (unwrap! (map-get? token-listings token-id) err-listing-not-found))
    (price (get price listing))
    (seller (get seller listing))
    (royalty-info (unwrap! (map-get? token-royalty token-id) err-token-not-found))
    (creator (get creator royalty-info))
    (royalty-percent (get royalty-percent royalty-info))
    (marketplace-fee (var-get marketplace-fee-percent))
    (royalty-amount (/ (* price royalty-percent) u10000))
    (marketplace-fee-amount (/ (* price marketplace-fee) u10000))
    (seller-amount (- price (+ royalty-amount marketplace-fee-amount)))
    (buyer-balance (get-user-balance tx-sender))
  )
    (asserts! (not (is-eq tx-sender seller)) err-same-seller-buyer)
    (asserts! (get active listing) err-listing-not-found)
    (asserts! (>= buyer-balance price) err-insufficient-funds)
    
    (map-set user-balances tx-sender (- buyer-balance price))
    (map-set user-balances seller 
      (+ (get-user-balance seller) seller-amount))
    
    (if (> royalty-amount u0)
      (map-set user-balances creator 
        (+ (get-user-balance creator) royalty-amount))
      true
    )
    
    (if (> marketplace-fee-amount u0)
      (map-set user-balances contract-owner 
        (+ (get-user-balance contract-owner) marketplace-fee-amount))
      true
    )
    
    (try! (nft-transfer? marketplace-nft token-id seller tx-sender))
    (map-delete token-listings token-id)
    (ok true)
  )
)

(define-public (set-marketplace-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u1000) err-invalid-royalty)
    (var-set marketplace-fee-percent new-fee)
    (ok true)
  )
)

(define-public (batch-mint (recipients (list 20 principal)) (uris (list 20 (string-ascii 256))) (royalty-percents (list 20 uint)))
  (let ((recipient-count (len recipients)))
    (asserts! (is-eq recipient-count (len uris)) err-invalid-royalty)
    (asserts! (is-eq recipient-count (len royalty-percents)) err-invalid-royalty)
    (ok (map mint-nft-helper recipients uris royalty-percents))
  )
)

(define-private (mint-nft-helper (recipient principal) (uri (string-ascii 256)) (royalty-percent uint))
  (mint-nft recipient uri royalty-percent)
)

(define-public (emergency-unlist (token-id uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-delete token-listings token-id)
    (ok true)
  )
)

(define-read-only (get-marketplace-stats)
  (ok {
    total-tokens: (- (var-get next-token-id) u1),
    marketplace-fee: (var-get marketplace-fee-percent),
    contract-balance: (stx-get-balance (as-contract tx-sender))
  })
)

(define-read-only (get-token-info (token-id uint))
  (ok {
    uri: (map-get? token-uri token-id),
    owner: (nft-get-owner? marketplace-nft token-id),
    royalty: (map-get? token-royalty token-id),
    listing: (map-get? token-listings token-id)
  })
)

(define-read-only (get-tokens-by-owner (owner principal))
  (ok (filter check-token-owner (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19 u20)))
)

(define-private (check-token-owner (token-id uint))
  (is-eq (nft-get-owner? marketplace-nft token-id) (some tx-sender))
)

(define-public (make-offer (token-id uint) (offer-amount uint))
  (let ((token-owner (unwrap! (nft-get-owner? marketplace-nft token-id) err-token-not-found)))
    (asserts! (not (is-eq tx-sender token-owner)) err-same-seller-buyer)
    (asserts! (> offer-amount u0) err-invalid-price)
    (asserts! (>= (get-user-balance tx-sender) offer-amount) err-insufficient-funds)
    (ok true)
  )
)

(define-public (accept-offer (token-id uint) (buyer principal) (offer-amount uint))
  (let (
    (token-owner (unwrap! (nft-get-owner? marketplace-nft token-id) err-token-not-found))
    (royalty-info (unwrap! (map-get? token-royalty token-id) err-token-not-found))
    (creator (get creator royalty-info))
    (royalty-percent (get royalty-percent royalty-info))
    (marketplace-fee (var-get marketplace-fee-percent))
    (royalty-amount (/ (* offer-amount royalty-percent) u10000))
    (marketplace-fee-amount (/ (* offer-amount marketplace-fee) u10000))
    (seller-amount (- offer-amount (+ royalty-amount marketplace-fee-amount)))
    (buyer-balance (get-user-balance buyer))
  )
    (asserts! (is-eq tx-sender token-owner) err-not-token-owner)
    (asserts! (>= buyer-balance offer-amount) err-insufficient-funds)
    
    (map-set user-balances buyer (- buyer-balance offer-amount))
    (map-set user-balances tx-sender 
      (+ (get-user-balance tx-sender) seller-amount))
    
    (if (> royalty-amount u0)
      (map-set user-balances creator 
        (+ (get-user-balance creator) royalty-amount))
      true
    )
    
    (if (> marketplace-fee-amount u0)
      (map-set user-balances contract-owner 
        (+ (get-user-balance contract-owner) marketplace-fee-amount))
      true
    )
    
    (try! (nft-transfer? marketplace-nft token-id tx-sender buyer))
    (map-delete token-listings token-id)
    (ok true)
  )
)

(define-read-only (calculate-fees (price uint) (royalty-percent uint))
  (let (
    (marketplace-fee (var-get marketplace-fee-percent))
    (royalty-amount (/ (* price royalty-percent) u10000))
    (marketplace-fee-amount (/ (* price marketplace-fee) u10000))
    (seller-amount (- price (+ royalty-amount marketplace-fee-amount)))
  )
    (ok {
      royalty-amount: royalty-amount,
      marketplace-fee-amount: marketplace-fee-amount,
      seller-amount: seller-amount,
      total-fees: (+ royalty-amount marketplace-fee-amount)
    })
  )
)

(define-public (gift-nft (token-id uint) (recipient principal))
  (let ((token-owner (unwrap! (nft-get-owner? marketplace-nft token-id) err-token-not-found)))
    (asserts! (is-eq tx-sender token-owner) err-not-token-owner)
    (map-delete token-listings token-id)
    (try! (nft-transfer? marketplace-nft token-id tx-sender recipient))
    (ok true)
  )
)

(define-read-only (get-active-listings)
  (ok (filter is-listing-active (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19 u20)))
)

(define-private (is-listing-active (token-id uint))
  (match (map-get? token-listings token-id)
    listing (get active listing)
    false
  )
)

(define-public (burn-nft (token-id uint))
  (let ((token-owner (unwrap! (nft-get-owner? marketplace-nft token-id) err-token-not-found)))
    (asserts! (is-eq tx-sender token-owner) err-not-token-owner)
    (map-delete token-listings token-id)
    (map-delete token-uri token-id)
    (map-delete token-royalty token-id)
    (try! (nft-burn? marketplace-nft token-id tx-sender))
    (ok true)
  )
)

(define-read-only (get-collection-stats)
  (ok {
    total-supply: (- (var-get next-token-id) u1),
    marketplace-fee: (var-get marketplace-fee-percent),
    total-volume: u0,
    active-listings: (len (filter is-listing-active (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19 u20)))
  })
)
