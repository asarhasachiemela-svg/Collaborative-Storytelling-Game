(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-voted (err u102))
(define-constant err-insufficient-votes (err u103))
(define-constant err-chapter-not-pending (err u104))
(define-constant err-invalid-chapter (err u105))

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
