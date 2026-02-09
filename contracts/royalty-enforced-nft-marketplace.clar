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
(define-constant err-auction-exists (err u109))
(define-constant err-auction-not-found (err u110))
(define-constant err-auction-ended (err u111))
(define-constant err-auction-not-ended (err u112))
(define-constant err-bid-too-low (err u113))
(define-constant err-auction-owner-bid (err u114))
(define-constant err-invalid-duration (err u115))
(define-constant err-not-whitelisted (err u116))
(define-constant err-whitelist-not-found (err u117))
(define-constant err-offer-not-found (err u118))
(define-constant err-rental-not-found (err u119))
(define-constant err-not-creator (err u120))

(define-data-var next-token-id uint u1)
(define-data-var marketplace-fee-percent uint u250)

(define-map token-uri uint (string-ascii 256))
(define-map token-royalty uint {creator: principal, royalty-percent: uint})
(define-map token-listings uint {seller: principal, price: uint, active: bool})
(define-map user-balances principal uint)
(define-map token-auctions uint {seller: principal, min-bid: uint, current-bid: uint, highest-bidder: (optional principal), end-block: uint, active: bool})
(define-map auction-bids {token-id: uint, bidder: principal} uint)
(define-map token-offers {token-id: uint, offerer: principal} uint)
(define-map token-rentals uint {tenant: principal, expires-at: uint})
(define-map collection-whitelists principal (list 100 principal))
(define-map whitelist-enabled principal bool)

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

(define-read-only (get-auction (token-id uint))
  (ok (map-get? token-auctions token-id))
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

(define-public (start-auction (token-id uint) (min-bid uint) (duration-blocks uint))
  (let ((owner (unwrap! (nft-get-owner? marketplace-nft token-id) err-token-not-found)))
    (asserts! (is-eq tx-sender owner) err-not-token-owner)
    (asserts! (> min-bid u0) err-invalid-price)
    (asserts! (and (>= duration-blocks u144) (<= duration-blocks u4320)) err-invalid-duration)
    (asserts! (is-none (map-get? token-auctions token-id)) err-auction-exists)
    (asserts! (is-none (map-get? token-listings token-id)) err-listing-exists)
    (map-set token-auctions token-id {
      seller: tx-sender,
      min-bid: min-bid,
      current-bid: u0,
      highest-bidder: none,
      end-block: (+ stacks-block-height duration-blocks),
      active: true
    })
    (ok true)
  )
)

(define-public (place-bid (token-id uint) (bid-amount uint))
  (let (
    (auction (unwrap! (map-get? token-auctions token-id) err-auction-not-found))
    (seller (get seller auction))
    (current-bid (get current-bid auction))
    (min-bid (get min-bid auction))
    (end-block (get end-block auction))
    (highest-bidder (get highest-bidder auction))
    (user-balance (get-user-balance tx-sender))
    (required-bid (if (> current-bid u0) (+ current-bid u1) min-bid))
  )
    (asserts! (get active auction) err-auction-not-found)
    (asserts! (<= stacks-block-height end-block) err-auction-ended)
    (asserts! (not (is-eq tx-sender seller)) err-auction-owner-bid)
    (asserts! (>= bid-amount required-bid) err-bid-too-low)
    (asserts! (>= user-balance bid-amount) err-insufficient-funds)
    
    (match highest-bidder
      prev-bidder (map-set user-balances prev-bidder 
                    (+ (get-user-balance prev-bidder) current-bid))
      true
    )
    
    (map-set user-balances tx-sender (- user-balance bid-amount))
    (map-set auction-bids {token-id: token-id, bidder: tx-sender} bid-amount)
    (map-set token-auctions token-id (merge auction {
      current-bid: bid-amount,
      highest-bidder: (some tx-sender)
    }))
    (ok true)
  )
)

(define-public (finalize-auction (token-id uint))
  (let (
    (auction (unwrap! (map-get? token-auctions token-id) err-auction-not-found))
    (seller (get seller auction))
    (current-bid (get current-bid auction))
    (highest-bidder (get highest-bidder auction))
    (end-block (get end-block auction))
    (royalty-info (unwrap! (map-get? token-royalty token-id) err-token-not-found))
    (creator (get creator royalty-info))
    (royalty-percent (get royalty-percent royalty-info))
    (marketplace-fee (var-get marketplace-fee-percent))
  )
    (asserts! (get active auction) err-auction-not-found)
    (asserts! (> stacks-block-height end-block) err-auction-not-ended)
    
    (if (> current-bid u0)
      (match highest-bidder
        winner (begin
          (let (
            (royalty-amount (/ (* current-bid royalty-percent) u10000))
            (marketplace-fee-amount (/ (* current-bid marketplace-fee) u10000))
            (seller-amount (- current-bid (+ royalty-amount marketplace-fee-amount)))
          )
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
            (try! (nft-transfer? marketplace-nft token-id seller winner))
          )
        )
        true
      )
      true
    )
    
    (map-delete token-auctions token-id)
    (ok true)
  )
)

(define-public (cancel-auction (token-id uint))
  (let (
    (auction (unwrap! (map-get? token-auctions token-id) err-auction-not-found))
    (seller (get seller auction))
    (current-bid (get current-bid auction))
    (highest-bidder (get highest-bidder auction))
  )
    (asserts! (is-eq tx-sender seller) err-not-token-owner)
    (asserts! (get active auction) err-auction-not-found)
    (asserts! (is-eq current-bid u0) err-bid-too-low)
    
    (map-delete token-auctions token-id)
    (ok true)
  )
)

(define-public (list-nft (token-id uint) (price uint))
  (let ((owner (unwrap! (nft-get-owner? marketplace-nft token-id) err-token-not-found)))
    (asserts! (is-eq tx-sender owner) err-not-token-owner)
    (asserts! (> price u0) err-invalid-price)
    (asserts! (is-none (map-get? token-listings token-id)) err-listing-exists)
    (asserts! (is-none (map-get? token-auctions token-id)) err-auction-exists)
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

(define-public (update-royalty (token-id uint) (new-royalty-percent uint) (new-creator principal))
  (let ((royalty-info (unwrap! (map-get? token-royalty token-id) err-token-not-found)))
    (asserts! (is-eq tx-sender (get creator royalty-info)) err-not-creator)
    (asserts! (>= new-royalty-percent u0) err-invalid-royalty)
    (asserts! (<= new-royalty-percent u5000) err-invalid-royalty)
    (map-set token-royalty token-id {creator: new-creator, royalty-percent: new-royalty-percent})
    (ok true)
  )
)

(define-public (rent-nft (token-id uint) (tenant principal) (duration-blocks uint))
  (let ((token-owner (unwrap! (nft-get-owner? marketplace-nft token-id) err-token-not-found)))
    (asserts! (is-eq tx-sender token-owner) err-not-token-owner)
    (asserts! (> duration-blocks u0) err-invalid-duration)
    (map-set token-rentals token-id {tenant: tenant, expires-at: (+ stacks-block-height duration-blocks)})
    (ok true)
  )
)

(define-public (revoke-rental (token-id uint))
  (let ((token-owner (unwrap! (nft-get-owner? marketplace-nft token-id) err-token-not-found)))
    (asserts! (is-eq tx-sender token-owner) err-not-token-owner)
    (asserts! (is-some (map-get? token-rentals token-id)) err-rental-not-found)
    (map-delete token-rentals token-id)
    (ok true)
  )
)

(define-read-only (get-rental-info (token-id uint))
  (ok (map-get? token-rentals token-id))
)

(define-read-only (is-rented (token-id uint))
  (match (map-get? token-rentals token-id)
    rental (> (get expires-at rental) stacks-block-height)
    false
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
    listing: (map-get? token-listings token-id),
    auction: (map-get? token-auctions token-id)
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

(define-read-only (get-offer (token-id uint) (offerer principal))
  (ok (map-get? token-offers {token-id: token-id, offerer: offerer}))
)

(define-public (make-offer-escrow (token-id uint) (offer-amount uint))
  (let (
    (token-owner (unwrap! (nft-get-owner? marketplace-nft token-id) err-token-not-found))
    (balance (get-user-balance tx-sender))
    (existing-offer (map-get? token-offers {token-id: token-id, offerer: tx-sender}))
  )
    (asserts! (not (is-eq tx-sender token-owner)) err-same-seller-buyer)
    (asserts! (> offer-amount u0) err-invalid-price)
    (asserts! (>= balance offer-amount) err-insufficient-funds)
    (match existing-offer
      prev (map-set user-balances tx-sender (+ balance prev))
      true
    )
    (map-set user-balances tx-sender (- (get-user-balance tx-sender) offer-amount))
    (map-set token-offers {token-id: token-id, offerer: tx-sender} offer-amount)
    (ok true)
  )
)

(define-public (cancel-offer-escrow (token-id uint))
  (let (
    (offer-amount (unwrap! (map-get? token-offers {token-id: token-id, offerer: tx-sender}) err-offer-not-found))
    (balance (get-user-balance tx-sender))
  )
    (map-set user-balances tx-sender (+ balance offer-amount))
    (map-delete token-offers {token-id: token-id, offerer: tx-sender})
    (ok true)
  )
)

(define-public (accept-offer-escrow (token-id uint) (offerer principal))
  (let (
    (token-owner (unwrap! (nft-get-owner? marketplace-nft token-id) err-token-not-found))
    (offer-amount (unwrap! (map-get? token-offers {token-id: token-id, offerer: offerer}) err-offer-not-found))
    (royalty-info (unwrap! (map-get? token-royalty token-id) err-token-not-found))
    (creator (get creator royalty-info))
    (royalty-percent (get royalty-percent royalty-info))
    (marketplace-fee (var-get marketplace-fee-percent))
    (royalty-amount (/ (* offer-amount royalty-percent) u10000))
    (marketplace-fee-amount (/ (* offer-amount marketplace-fee) u10000))
    (seller-amount (- offer-amount (+ royalty-amount marketplace-fee-amount)))
  )
    (asserts! (is-eq tx-sender token-owner) err-not-token-owner)
    (map-set user-balances tx-sender (+ (get-user-balance tx-sender) seller-amount))
    (if (> royalty-amount u0)
      (map-set user-balances creator (+ (get-user-balance creator) royalty-amount))
      true
    )
    (if (> marketplace-fee-amount u0)
      (map-set user-balances contract-owner (+ (get-user-balance contract-owner) marketplace-fee-amount))
      true
    )
    (try! (nft-transfer? marketplace-nft token-id token-owner offerer))
    (map-delete token-listings token-id)
    (map-delete token-offers {token-id: token-id, offerer: offerer})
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
    (map-delete token-auctions token-id)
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
    (map-delete token-auctions token-id)
    (map-delete token-uri token-id)
    (map-delete token-royalty token-id)
    (try! (nft-burn? marketplace-nft token-id tx-sender))
    (ok true)
  )
)

(define-public (update-token-uri (token-id uint) (new-uri (string-ascii 256)))
  (let ((token-owner (unwrap! (nft-get-owner? marketplace-nft token-id) err-token-not-found)))
    (asserts! (is-eq tx-sender token-owner) err-not-token-owner)
    (map-set token-uri token-id new-uri)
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

(define-public (enable-whitelist (creator principal))
  (begin
    (asserts! (is-eq tx-sender creator) err-not-token-owner)
    (map-set whitelist-enabled creator true)
    (ok true)
  )
)

(define-public (disable-whitelist (creator principal))
  (begin
    (asserts! (is-eq tx-sender creator) err-not-token-owner)
    (map-set whitelist-enabled creator false)
    (ok true)
  )
)

(define-public (add-to-whitelist (creator principal) (addresses (list 100 principal)))
  (let ((current-whitelist (default-to (list) (map-get? collection-whitelists creator))))
    (asserts! (is-eq tx-sender creator) err-not-token-owner)
    (map-set collection-whitelists creator addresses)
    (ok true)
  )
)

(define-public (remove-from-whitelist (creator principal) (new-whitelist (list 100 principal)))
  (begin
    (asserts! (is-eq tx-sender creator) err-not-token-owner)
    (map-set collection-whitelists creator new-whitelist)
    (ok true)
  )
)

(define-read-only (is-whitelisted (creator principal) (address principal))
  (let ((whitelist (default-to (list) (map-get? collection-whitelists creator)))
        (enabled (default-to false (map-get? whitelist-enabled creator))))
    (ok {
      enabled: enabled,
      whitelisted: (if enabled (is-some (index-of? whitelist address)) true)
    })
  )
)

(define-read-only (get-whitelist (creator principal))
  (ok (map-get? collection-whitelists creator))
)

(define-public (buy-nft-whitelisted (token-id uint))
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
    (whitelist (default-to (list) (map-get? collection-whitelists creator)))
    (enabled (default-to false (map-get? whitelist-enabled creator)))
  )
    (asserts! (not (is-eq tx-sender seller)) err-same-seller-buyer)
    (asserts! (get active listing) err-listing-not-found)
    (asserts! (>= (stx-get-balance tx-sender) price) err-insufficient-funds)
    (asserts! (or (not enabled) (is-some (index-of? whitelist tx-sender))) err-not-whitelisted)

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
