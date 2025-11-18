(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-voted (err u102))
(define-constant err-insufficient-votes (err u103))
(define-constant err-chapter-not-pending (err u104))
(define-constant err-invalid-chapter (err u105))

(define-constant err-invalid-collaborator (err u109))
(define-constant err-collaboration-exists (err u110))
(define-constant err-not-collaborator (err u111))
(define-constant err-collaboration-not-found (err u112))


(define-data-var story-id uint u0)
(define-data-var chapter-count uint u0)
(define-data-var min-votes-required uint u3)

(define-map stories
  { story-id: uint }
  {
    title: (string-ascii 100),
    author: principal,
    content: (string-ascii 1000),
    created-at: uint,
    is-canon: bool
  }
)

(define-map chapters
  { chapter-id: uint }
  {
    story-id: uint,
    title: (string-ascii 100),
    content: (string-ascii 1000),
    author: principal,
    votes-for: uint,
    votes-against: uint,
    created-at: uint,
    status: (string-ascii 20)
  }
)

(define-map chapter-votes
  { chapter-id: uint, voter: principal }
  { vote: bool }
)

(define-map user-reputation
  { user: principal }
  { reputation: uint }
)

(define-read-only (get-story (id uint))
  (map-get? stories { story-id: id })
)

(define-read-only (get-chapter (id uint))
  (map-get? chapters { chapter-id: id })
)

(define-read-only (get-user-reputation (user principal))
  (default-to u0 (get reputation (map-get? user-reputation { user: user })))
)

(define-read-only (has-voted (chapter-id uint) (voter principal))
  (is-some (map-get? chapter-votes { chapter-id: chapter-id, voter: voter }))
)

(define-read-only (get-current-story-id)
  (var-get story-id)
)

(define-read-only (get-current-chapter-count)
  (var-get chapter-count)
)

(define-public (create-story (title (string-ascii 100)) (content (string-ascii 1000)))
  (let ((new-story-id (+ (var-get story-id) u1)))
    (map-set stories
      { story-id: new-story-id }
      {
        title: title,
        author: tx-sender,
        content: content,
        created-at: stacks-block-height,
        is-canon: true
      }
    )
    (var-set story-id new-story-id)
    (increase-reputation tx-sender u5)
    (ok new-story-id)
  )
)

(define-public (submit-chapter (parent-story-id uint) (title (string-ascii 100)) (content (string-ascii 1000)))
  (let ((new-chapter-id (+ (var-get chapter-count) u1)))
    (asserts! (is-some (map-get? stories { story-id: parent-story-id })) err-not-found)
    (map-set chapters
      { chapter-id: new-chapter-id }
      {
        story-id: parent-story-id,
        title: title,
        content: content,
        author: tx-sender,
        votes-for: u0,
        votes-against: u0,
        created-at: stacks-block-height,
        status: "pending"
      }
    )
    (var-set chapter-count new-chapter-id)
    (ok new-chapter-id)
  )
)

(define-public (vote-chapter (chapter-id uint) (vote-for bool))
  (let (
    (chapter-data (unwrap! (map-get? chapters { chapter-id: chapter-id }) err-not-found))
    (current-votes-for (get votes-for chapter-data))
    (current-votes-against (get votes-against chapter-data))
  )
    (asserts! (not (has-voted chapter-id tx-sender)) err-already-voted)
    (asserts! (is-eq (get status chapter-data) "pending") err-chapter-not-pending)
    
    (map-set chapter-votes
      { chapter-id: chapter-id, voter: tx-sender }
      { vote: vote-for }
    )
    
    (map-set chapters
      { chapter-id: chapter-id }
      (merge chapter-data {
        votes-for: (if vote-for (+ current-votes-for u1) current-votes-for),
        votes-against: (if vote-for current-votes-against (+ current-votes-against u1))
      })
    )
    
    (try! (check-voting-outcome chapter-id))
    (ok true)
  )
)

(define-private (check-voting-outcome (chapter-id uint))
  (let (
    (chapter-data (unwrap! (map-get? chapters { chapter-id: chapter-id }) err-not-found))
    (votes-for (get votes-for chapter-data))
    (votes-against (get votes-against chapter-data))
    (total-votes (+ votes-for votes-against))
    (min-votes (var-get min-votes-required))
  )
    (if (>= total-votes min-votes)
      (if (> votes-for votes-against)
        (begin
          (map-set chapters
            { chapter-id: chapter-id }
            (merge chapter-data { status: "approved" })
          )
          (make-chapter-canon chapter-id)
        )
        (begin
          (map-set chapters
            { chapter-id: chapter-id }
            (merge chapter-data { status: "rejected" })
          )
          (ok true)
        )
      )
      (ok true)
    )
  )
)

(define-private (make-chapter-canon (chapter-id uint))
  (let (
    (chapter-data (unwrap! (map-get? chapters { chapter-id: chapter-id }) err-not-found))
    (author (get author chapter-data))
    (story-id-val (get story-id chapter-data))
    (new-story-id (+ (var-get story-id) u1))
  )
    (map-set stories
      { story-id: new-story-id }
      {
        title: (get title chapter-data),
        author: author,
        content: (get content chapter-data),
        created-at: stacks-block-height,
        is-canon: true
      }
    )
    (var-set story-id new-story-id)
    (increase-reputation author u10)
    (ok true)
  )
)

(define-private (increase-reputation (user principal) (amount uint))
  (let ((current-rep (get-user-reputation user)))
    (map-set user-reputation
      { user: user }
      { reputation: (+ current-rep amount) }
    )
  )
)

(define-public (set-min-votes (new-min uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set min-votes-required new-min)
    (ok true)
  )
)

(define-read-only (get-chapter-with-votes (chapter-id uint))
  (match (map-get? chapters { chapter-id: chapter-id })
    chapter-data (some {
      chapter: chapter-data,
      vote-ratio: (if (> (+ (get votes-for chapter-data) (get votes-against chapter-data)) u0)
        (/ (* (get votes-for chapter-data) u100) (+ (get votes-for chapter-data) (get votes-against chapter-data)))
        u0
      )
    })
    none
  )
)


(define-map story-metrics
  { story-id: uint }
  {
    view-count: uint,
    engagement-score: uint,
    last-viewed: uint,
    total-chapters: uint
  }
)

(define-map user-analytics
  { user: principal }
  {
    total-views: uint,
    stories-created: uint,
    chapters-submitted: uint,
    engagement-rating: uint
  }
)

(define-data-var leaderboard-updated uint u0)

(define-read-only (get-story-metrics (id uint))
  (default-to 
    { view-count: u0, engagement-score: u0, last-viewed: u0, total-chapters: u0 }
    (map-get? story-metrics { story-id: id })
  )
)

(define-read-only (get-user-analytics (user principal))
  (default-to 
    { total-views: u0, stories-created: u0, chapters-submitted: u0, engagement-rating: u0 }
    (map-get? user-analytics { user: user })
  )
)

(define-public (record-story-view (id uint))
  (let (
    (current-metrics (get-story-metrics id))
    (story-data (unwrap! (get-story id) err-not-found))
    (story-author (get author story-data))
    (current-user-analytics (get-user-analytics story-author))
  )
    (map-set story-metrics
      { story-id: id }
      (merge current-metrics {
        view-count: (+ (get view-count current-metrics) u1),
        last-viewed: stacks-block-height
      })
    )
    (map-set user-analytics
      { user: story-author }
      (merge current-user-analytics {
        total-views: (+ (get total-views current-user-analytics) u1)
      })
    )
    (ok true)
  )
)

(define-public (update-story-engagement (id uint))
  (let (
    (current-metrics (get-story-metrics id))
    (view-count (get view-count current-metrics))
    (num-chapters (count-story-chapters id))
    (engagement-score (calculate-engagement-score view-count num-chapters))
  )
    (map-set story-metrics
      { story-id: id }
      (merge current-metrics {
        total-chapters: num-chapters,
        engagement-score: engagement-score
      })
    )
    (ok engagement-score)
  )
)


(define-private (count-story-chapters (id uint))
  u1
)

(define-private (calculate-engagement-score (views uint) (num-chapters uint))
  (+ (* views u2) (* num-chapters u5))
)

(define-read-only (get-top-stories (limit uint))
  (let (
    (current-story-count (var-get story-id))
    (story-ids (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10))
  )
    (filter is-valid-story-with-metrics story-ids)
  )
)



(define-private (is-valid-story-with-metrics (id uint))
  (and 
    (is-some (get-story id))
    (> (get engagement-score (get-story-metrics id)) u0)
  )
)

(define-private (update-user-story-count (user principal))
  (let ((current-analytics (get-user-analytics user)))
    (map-set user-analytics
      { user: user }
      (merge current-analytics {
        stories-created: (+ (get stories-created current-analytics) u1)
      })
    )
  )
)

(define-private (update-user-chapter-count (user principal))
  (let ((current-analytics (get-user-analytics user)))
    (map-set user-analytics
      { user: user }
      (merge current-analytics {
        chapters-submitted: (+ (get chapters-submitted current-analytics) u1)
      })
    )
  )
)

(define-map story-tips
  { story-id: uint, tipper: principal }
  { amount: uint, tipped-at: uint }
)

(define-map creator-earnings
  { creator: principal }
  { total-earned: uint, withdrawn: uint }
)

(define-map chapter-tips
  { chapter-id: uint, tipper: principal }
  { amount: uint, tipped-at: uint }
)

(define-constant err-invalid-amount (err u106))
(define-constant err-insufficient-balance (err u107))
(define-constant err-transfer-failed (err u108))
(define-constant min-tip-amount u1000000)

(define-read-only (get-creator-earnings (creator principal))
  (default-to 
    { total-earned: u0, withdrawn: u0 }
    (map-get? creator-earnings { creator: creator })
  )
)

(define-read-only (get-pending-earnings (creator principal))
  (let ((earnings-data (get-creator-earnings creator)))
    (- (get total-earned earnings-data) (get withdrawn earnings-data))
  )
)

(define-read-only (get-story-tip (id uint) (tipper principal))
  (map-get? story-tips { story-id: id, tipper: tipper })
)

(define-public (tip-story (id uint) (amount uint))
  (let (
    (story-data (unwrap! (get-story id) err-not-found))
    (author (get author story-data))
    (current-earnings (get-creator-earnings author))
  )
    (asserts! (>= amount min-tip-amount) err-invalid-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set story-tips
      { story-id: id, tipper: tx-sender }
      { amount: amount, tipped-at: stacks-block-height }
    )
    
    (map-set creator-earnings
      { creator: author }
      (merge current-earnings {
        total-earned: (+ (get total-earned current-earnings) amount)
      })
    )
    (ok true)
  )
)

(define-public (tip-chapter (id uint) (amount uint))
  (let (
    (chapter-data (unwrap! (get-chapter id) err-not-found))
    (author (get author chapter-data))
    (current-earnings (get-creator-earnings author))
  )
    (asserts! (>= amount min-tip-amount) err-invalid-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set chapter-tips
      { chapter-id: id, tipper: tx-sender }
      { amount: amount, tipped-at: stacks-block-height }
    )
    
    (map-set creator-earnings
      { creator: author }
      (merge current-earnings {
        total-earned: (+ (get total-earned current-earnings) amount)
      })
    )
    (ok true)
  )
)

(define-public (withdraw-earnings)
  (let (
    (earnings-data (get-creator-earnings tx-sender))
    (pending-amount (- (get total-earned earnings-data) (get withdrawn earnings-data)))
  )
    (asserts! (> pending-amount u0) err-insufficient-balance)
    (try! (as-contract (stx-transfer? pending-amount tx-sender tx-sender)))
    
    (map-set creator-earnings
      { creator: tx-sender }
      (merge earnings-data {
        withdrawn: (get total-earned earnings-data)
      })
    )
    (ok pending-amount)
  )
)

(define-map collaboration-requests
  { requester: principal, collaborator: principal, chapter-proposal-id: uint }
  { status: (string-ascii 20), created-at: uint }
)

(define-map collaboration-partnerships
  { chapter-id: uint }
  { primary-author: principal, co-author: principal, rewards-split: bool }
)

(define-data-var chapter-proposal-count uint u0)

(define-read-only (get-collaboration-request (requester principal) (collaborator principal) (proposal-id uint))
  (map-get? collaboration-requests { requester: requester, collaborator: collaborator, chapter-proposal-id: proposal-id })
)

(define-read-only (get-collaboration-partnership (chapter-id uint))
  (map-get? collaboration-partnerships { chapter-id: chapter-id })
)

(define-public (request-collaboration (collaborator principal) (proposal-id uint))
  (begin
    (asserts! (not (is-eq tx-sender collaborator)) err-invalid-collaborator)
    (asserts! (is-none (get-collaboration-request tx-sender collaborator proposal-id)) err-collaboration-exists)
    (map-set collaboration-requests
      { requester: tx-sender, collaborator: collaborator, chapter-proposal-id: proposal-id }
      { status: "pending", created-at: stacks-block-height }
    )
    (ok true)
  )
)

(define-public (accept-collaboration (requester principal) (proposal-id uint))
  (let (
    (request-data (unwrap! (get-collaboration-request requester tx-sender proposal-id) err-collaboration-not-found))
  )
    (asserts! (is-eq (get status request-data) "pending") err-collaboration-not-found)
    (map-set collaboration-requests
      { requester: requester, collaborator: tx-sender, chapter-proposal-id: proposal-id }
      (merge request-data { status: "accepted" })
    )
    (ok true)
  )
)

(define-public (submit-collaborative-chapter 
  (parent-story-id uint) 
  (title (string-ascii 100)) 
  (content (string-ascii 1000))
  (co-author principal)
  (proposal-id uint))
  (let (
    (new-chapter-id (+ (var-get chapter-count) u1))
    (collab-request (unwrap! (get-collaboration-request tx-sender co-author proposal-id) err-collaboration-not-found))
  )
    (asserts! (is-eq (get status collab-request) "accepted") err-not-collaborator)
    (asserts! (is-some (map-get? stories { story-id: parent-story-id })) err-not-found)
    (map-set chapters
      { chapter-id: new-chapter-id }
      {
        story-id: parent-story-id,
        title: title,
        content: content,
        author: tx-sender,
        votes-for: u0,
        votes-against: u0,
        created-at: stacks-block-height,
        status: "pending"
      }
    )
    (map-set collaboration-partnerships
      { chapter-id: new-chapter-id }
      { primary-author: tx-sender, co-author: co-author, rewards-split: false }
    )
    (var-set chapter-count new-chapter-id)
    (ok new-chapter-id)
  )
)

(define-public (distribute-collaboration-rewards (chapter-id uint))
  (let (
    (partnership (unwrap! (get-collaboration-partnership chapter-id) err-collaboration-not-found))
    (chapter-data (unwrap! (get-chapter chapter-id) err-not-found))
    (primary (get primary-author partnership))
    (co-auth (get co-author partnership))
  )
    (asserts! (is-eq (get status chapter-data) "approved") err-invalid-chapter)
    (asserts! (not (get rewards-split partnership)) err-already-voted)
    (increase-reputation primary u5)
    (increase-reputation co-auth u5)
    (map-set collaboration-partnerships
      { chapter-id: chapter-id }
      (merge partnership { rewards-split: true })
    )
    (ok true)
  )
)