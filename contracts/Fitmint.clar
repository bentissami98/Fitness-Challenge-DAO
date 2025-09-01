(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_CHALLENGE_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_JOINED (err u102))
(define-constant ERR_NOT_PARTICIPANT (err u103))
(define-constant ERR_CHALLENGE_ENDED (err u104))
(define-constant ERR_MILESTONE_NOT_FOUND (err u105))
(define-constant ERR_MILESTONE_ALREADY_COMPLETED (err u106))
(define-constant ERR_INSUFFICIENT_STAKE (err u107))
(define-constant ERR_CHALLENGE_ACTIVE (err u108))
(define-constant ERR_INVALID_PROOF (err u109))

(define-data-var challenge-counter uint u0)
(define-data-var total-rewards-distributed uint u0)

(define-map challenges
  uint
  {
    creator: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    stake-amount: uint,
    reward-pool: uint,
    start-block: uint,
    end-block: uint,
    max-participants: uint,
    current-participants: uint,
    is-active: bool
  }
)

(define-map challenge-participants
  { challenge-id: uint, participant: principal }
  {
    joined-block: uint,
    stake-paid: uint,
    milestones-completed: uint,
    total-rewards: uint,
    is-active: bool
  }
)

(define-map challenge-milestones
  { challenge-id: uint, milestone-id: uint }
  {
    description: (string-ascii 200),
    reward-amount: uint,
    verification-required: bool,
    completion-count: uint
  }
)

(define-map milestone-completions
  { challenge-id: uint, milestone-id: uint, participant: principal }
  {
    completed-block: uint,
    proof-hash: (buff 32),
    verified: bool,
    reward-claimed: bool
  }
)

(define-map user-stats
  principal
  {
    challenges-joined: uint,
    challenges-completed: uint,
    total-rewards-earned: uint,
    total-milestones-completed: uint
  }
)

(define-public (create-challenge 
  (title (string-ascii 100))
  (description (string-ascii 500))
  (stake-amount uint)
  (duration-blocks uint)
  (max-participants uint))
  (let
    (
      (challenge-id (+ (var-get challenge-counter) u1))
      (start-block stacks-block-height)
      (end-block (+ stacks-block-height duration-blocks))
    )
    (map-set challenges challenge-id
      {
        creator: tx-sender,
        title: title,
        description: description,
        stake-amount: stake-amount,
        reward-pool: u0,
        start-block: start-block,
        end-block: end-block,
        max-participants: max-participants,
        current-participants: u0,
        is-active: true
      }
    )
    (var-set challenge-counter challenge-id)
    (ok challenge-id)
  )
)

(define-public (add-milestone
  (challenge-id uint)
  (milestone-id uint)
  (description (string-ascii 200))
  (reward-amount uint))
  (let
    (
      (challenge (unwrap! (map-get? challenges challenge-id) ERR_CHALLENGE_NOT_FOUND))
    )
    (asserts! (is-eq (get creator challenge) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (get is-active challenge) ERR_CHALLENGE_ENDED)
    (map-set challenge-milestones { challenge-id: challenge-id, milestone-id: milestone-id }
      {
        description: description,
        reward-amount: reward-amount,
        verification-required: true,
        completion-count: u0
      }
    )
    (ok true)
  )
)

(define-public (join-challenge (challenge-id uint))
  (let
    (
      (challenge (unwrap! (map-get? challenges challenge-id) ERR_CHALLENGE_NOT_FOUND))
      (stake-amount (get stake-amount challenge))
    )
    (asserts! (get is-active challenge) ERR_CHALLENGE_ENDED)
    (asserts! (< (get current-participants challenge) (get max-participants challenge)) ERR_CHALLENGE_ACTIVE)
    (asserts! (is-none (map-get? challenge-participants { challenge-id: challenge-id, participant: tx-sender })) ERR_ALREADY_JOINED)
    (asserts! (>= (stx-get-balance tx-sender) stake-amount) ERR_INSUFFICIENT_STAKE)
    
    (try! (stx-transfer? stake-amount tx-sender (as-contract tx-sender)))
    
    (map-set challenge-participants { challenge-id: challenge-id, participant: tx-sender }
      {
        joined-block: stacks-block-height,
        stake-paid: stake-amount,
        milestones-completed: u0,
        total-rewards: u0,
        is-active: true
      }
    )
    
    (map-set challenges challenge-id
      (merge challenge { 
        current-participants: (+ (get current-participants challenge) u1),
        reward-pool: (+ (get reward-pool challenge) stake-amount)
      })
    )
    
    (update-user-stats tx-sender u1 u0 u0 u0)
    (ok true)
  )
)

(define-public (complete-milestone 
  (challenge-id uint)
  (milestone-id uint)
  (proof-hash (buff 32)))
  (let
    (
      (challenge (unwrap! (map-get? challenges challenge-id) ERR_CHALLENGE_NOT_FOUND))
      (milestone (unwrap! (map-get? challenge-milestones { challenge-id: challenge-id, milestone-id: milestone-id }) ERR_MILESTONE_NOT_FOUND))
      (participant (unwrap! (map-get? challenge-participants { challenge-id: challenge-id, participant: tx-sender }) ERR_NOT_PARTICIPANT))
    )
    (asserts! (get is-active challenge) ERR_CHALLENGE_ENDED)
    (asserts! (< stacks-block-height (get end-block challenge)) ERR_CHALLENGE_ENDED)
    (asserts! (get is-active participant) ERR_NOT_PARTICIPANT)
    (asserts! (is-none (map-get? milestone-completions { challenge-id: challenge-id, milestone-id: milestone-id, participant: tx-sender })) ERR_MILESTONE_ALREADY_COMPLETED)
    
    (map-set milestone-completions { challenge-id: challenge-id, milestone-id: milestone-id, participant: tx-sender }
      {
        completed-block: stacks-block-height,
        proof-hash: proof-hash,
        verified: false,
        reward-claimed: false
      }
    )
    
    (map-set challenge-milestones { challenge-id: challenge-id, milestone-id: milestone-id }
      (merge milestone { completion-count: (+ (get completion-count milestone) u1) })
    )
    
    (map-set challenge-participants { challenge-id: challenge-id, participant: tx-sender }
      (merge participant { milestones-completed: (+ (get milestones-completed participant) u1) })
    )
    
    (ok true)
  )
)

(define-public (verify-milestone
  (challenge-id uint)
  (milestone-id uint)
  (participant principal))
  (let
    (
      (challenge (unwrap! (map-get? challenges challenge-id) ERR_CHALLENGE_NOT_FOUND))
      (completion (unwrap! (map-get? milestone-completions { challenge-id: challenge-id, milestone-id: milestone-id, participant: participant }) ERR_MILESTONE_NOT_FOUND))
    )
    (asserts! (is-eq (get creator challenge) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (not (get verified completion)) ERR_MILESTONE_ALREADY_COMPLETED)
    
    (map-set milestone-completions { challenge-id: challenge-id, milestone-id: milestone-id, participant: participant }
      (merge completion { verified: true })
    )
    (ok true)
  )
)

(define-public (claim-milestone-reward
  (challenge-id uint)
  (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? challenge-milestones { challenge-id: challenge-id, milestone-id: milestone-id }) ERR_MILESTONE_NOT_FOUND))
      (completion (unwrap! (map-get? milestone-completions { challenge-id: challenge-id, milestone-id: milestone-id, participant: tx-sender }) ERR_MILESTONE_NOT_FOUND))
      (participant (unwrap! (map-get? challenge-participants { challenge-id: challenge-id, participant: tx-sender }) ERR_NOT_PARTICIPANT))
      (reward-amount (get reward-amount milestone))
    )
    (asserts! (get verified completion) ERR_INVALID_PROOF)
    (asserts! (not (get reward-claimed completion)) ERR_MILESTONE_ALREADY_COMPLETED)
    
    (try! (as-contract (stx-transfer? reward-amount tx-sender tx-sender)))
    
    (map-set milestone-completions { challenge-id: challenge-id, milestone-id: milestone-id, participant: tx-sender }
      (merge completion { reward-claimed: true })
    )
    
    (map-set challenge-participants { challenge-id: challenge-id, participant: tx-sender }
      (merge participant { total-rewards: (+ (get total-rewards participant) reward-amount) })
    )
    
    (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) reward-amount))
    (update-user-stats tx-sender u0 u0 reward-amount u1)
    (ok reward-amount)
  )
)

(define-public (end-challenge (challenge-id uint))
  (let
    (
      (challenge (unwrap! (map-get? challenges challenge-id) ERR_CHALLENGE_NOT_FOUND))
    )
    (asserts! (is-eq (get creator challenge) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (get is-active challenge) ERR_CHALLENGE_ENDED)
    
    (map-set challenges challenge-id
      (merge challenge { is-active: false })
    )
    (ok true)
  )
)

(define-private (update-user-stats 
  (user principal)
  (challenges-joined uint)
  (challenges-completed uint)
  (rewards-earned uint)
  (milestones-completed uint))
  (let
    (
      (current-stats (default-to 
        { challenges-joined: u0, challenges-completed: u0, total-rewards-earned: u0, total-milestones-completed: u0 }
        (map-get? user-stats user)))
    )
    (map-set user-stats user
      {
        challenges-joined: (+ (get challenges-joined current-stats) challenges-joined),
        challenges-completed: (+ (get challenges-completed current-stats) challenges-completed),
        total-rewards-earned: (+ (get total-rewards-earned current-stats) rewards-earned),
        total-milestones-completed: (+ (get total-milestones-completed current-stats) milestones-completed)
      }
    )
  )
)

(define-read-only (get-challenge (challenge-id uint))
  (map-get? challenges challenge-id)
)

(define-read-only (get-challenge-participant (challenge-id uint) (participant principal))
  (map-get? challenge-participants { challenge-id: challenge-id, participant: participant })
)

(define-read-only (get-milestone (challenge-id uint) (milestone-id uint))
  (map-get? challenge-milestones { challenge-id: challenge-id, milestone-id: milestone-id })
)

(define-read-only (get-milestone-completion (challenge-id uint) (milestone-id uint) (participant principal))
  (map-get? milestone-completions { challenge-id: challenge-id, milestone-id: milestone-id, participant: participant })
)

(define-read-only (get-user-stats (user principal))
  (map-get? user-stats user)
)

(define-read-only (get-total-challenges)
  (var-get challenge-counter)
)

(define-read-only (get-total-rewards-distributed)
  (var-get total-rewards-distributed)
)

(define-read-only (is-challenge-active (challenge-id uint))
  (match (map-get? challenges challenge-id)
    challenge (and (get is-active challenge) (< stacks-block-height (get end-block challenge)))
    false
  )
)