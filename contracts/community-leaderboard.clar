;; Community Leaderboard & Reputation System
;; Tracks user performance across all challenges and builds reputation scores

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_USER_NOT_FOUND (err u201))
(define-constant ERR_INVALID_SCORE (err u202))
(define-constant ERR_ALREADY_RANKED (err u203))
(define-constant ERR_INSUFFICIENT_ACTIVITY (err u204))
(define-constant ERR_INVALID_PERIOD (err u205))

;; Reputation scoring constants
(define-constant MILESTONE_COMPLETION_POINTS u10)
(define-constant CHALLENGE_COMPLETION_BONUS u50)
(define-constant CONSISTENCY_MULTIPLIER u2)
(define-constant REPUTATION_DECAY_RATE u5) ;; Points lost per 1000 blocks of inactivity

;; Data variables for tracking system state
(define-data-var total-ranked-users uint u0)
(define-data-var leaderboard-season uint u1)
(define-data-var season-start-block uint u0)
(define-data-var season-duration uint u144000) ;; ~100 days in blocks

;; User reputation and performance tracking
(define-map user-reputation
  principal
  {
    reputation-score: uint,
    consistency-streak: uint,
    challenges-won: uint,
    average-completion-rate: uint,
    last-activity-block: uint,
    total-activity-days: uint,
    rank-tier: (string-ascii 20)
  }
)

;; Leaderboard rankings by season
(define-map season-leaderboard
  { season: uint, rank: uint }
  {
    user: principal,
    reputation-score: uint,
    achievements: uint,
    completion-rate: uint
  }
)

;; Achievement badges system
(define-map user-achievements
  { user: principal, achievement-id: uint }
  {
    achievement-name: (string-ascii 50),
    earned-block: uint,
    description: (string-ascii 100),
    points-awarded: uint
  }
)

;; Performance metrics per time period
(define-map user-performance-periods
  { user: principal, period: uint }
  {
    milestones-completed: uint,
    challenges-joined: uint,
    rewards-earned: uint,
    activity-score: uint,
    period-start: uint,
    period-end: uint
  }
)

;; Global statistics tracking
(define-map global-stats
  (string-ascii 30)
  uint
)

;; Initialize user in reputation system
(define-public (initialize-user-reputation (user principal))
  (let
    (
      (existing-rep (map-get? user-reputation user))
    )
    (asserts! (is-none existing-rep) ERR_ALREADY_RANKED)
    
    (map-set user-reputation user
      {
        reputation-score: u0,
        consistency-streak: u0,
        challenges-won: u0,
        average-completion-rate: u0,
        last-activity-block: stacks-block-height,
        total-activity-days: u0,
        rank-tier: "Beginner"
      }
    )
    
    (var-set total-ranked-users (+ (var-get total-ranked-users) u1))
    (ok true)
  )
)

;; Update user reputation based on activity
(define-public (update-user-reputation 
  (user principal)
  (milestones-completed uint)
  (challenge-completed bool)
  (activity-consistency uint))
  (let
    (
      (current-rep (unwrap! (map-get? user-reputation user) ERR_USER_NOT_FOUND))
      (blocks-since-activity (- stacks-block-height (get last-activity-block current-rep)))
      (decay-amount (* (/ blocks-since-activity u1000) REPUTATION_DECAY_RATE))
      (milestone-points (* milestones-completed MILESTONE_COMPLETION_POINTS))
      (completion-bonus (if challenge-completed CHALLENGE_COMPLETION_BONUS u0))
      (consistency-bonus (* activity-consistency CONSISTENCY_MULTIPLIER))
      (total-new-points (+ milestone-points (+ completion-bonus consistency-bonus)))
      (current-score (get reputation-score current-rep))
      (decayed-score (if (> current-score decay-amount) (- current-score decay-amount) u0))
      (new-score (+ decayed-score total-new-points))
      (new-streak (if challenge-completed (+ (get consistency-streak current-rep) u1) u0))
      (new-tier (if (>= new-score u1000) "Legend" (if (>= new-score u500) "Champion" (if (>= new-score u250) "Expert" (if (>= new-score u100) "Advanced" (if (>= new-score u50) "Intermediate" "Beginner"))))))
      (completion-rate (calculate-completion-rate-simple (get challenges-won current-rep) (get total-activity-days current-rep)))
    )
    
    (map-set user-reputation user
      {
        reputation-score: new-score,
        consistency-streak: new-streak,
        challenges-won: (+ (get challenges-won current-rep) (if challenge-completed u1 u0)),
        average-completion-rate: completion-rate,
        last-activity-block: stacks-block-height,
        total-activity-days: (+ (get total-activity-days current-rep) u1),
        rank-tier: new-tier
      }
    )
    
    (try! (update-season-leaderboard user new-score))
    (ok new-score)
  )
)

;; Award achievement badge to user
(define-public (award-achievement
  (user principal)
  (achievement-id uint)
  (achievement-name (string-ascii 50))
  (description (string-ascii 100))
  (points-awarded uint))
  (let
    (
      (existing-achievement (map-get? user-achievements { user: user, achievement-id: achievement-id }))
    )
    (asserts! (is-none existing-achievement) ERR_ALREADY_RANKED)
    
    (map-set user-achievements { user: user, achievement-id: achievement-id }
      {
        achievement-name: achievement-name,
        earned-block: stacks-block-height,
        description: description,
        points-awarded: points-awarded
      }
    )
    
    ;; Add achievement points to reputation
    (try! (add-reputation-points user points-awarded))
    (ok true)
  )
)

;; Update season leaderboard
(define-public (update-season-leaderboard (user principal) (score uint))
  (let
    (
      (current-season (var-get leaderboard-season))
      (user-rep (unwrap! (map-get? user-reputation user) ERR_USER_NOT_FOUND))
      (completion-rate (get average-completion-rate user-rep))
      (achievements u0) ;; Simplified for now
      (next-rank (+ (var-get total-ranked-users) u1))
    )
    
    (map-set season-leaderboard { season: current-season, rank: next-rank }
      {
        user: user,
        reputation-score: score,
        achievements: achievements,
        completion-rate: completion-rate
      }
    )
    
    (ok next-rank)
  )
)

;; Start new leaderboard season
(define-public (start-new-season)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set leaderboard-season (+ (var-get leaderboard-season) u1))
    (var-set season-start-block stacks-block-height)
    (ok (var-get leaderboard-season))
  )
)

;; Record user performance for time period
(define-public (record-performance-period
  (user principal)
  (period uint)
  (milestones-completed uint)
  (challenges-joined uint)
  (rewards-earned uint))
  (let
    (
      (activity-score (calculate-activity-score milestones-completed challenges-joined rewards-earned))
      (period-start (* period u14400)) ;; ~10 days per period
      (period-end (+ period-start u14400))
    )
    
    (map-set user-performance-periods { user: user, period: period }
      {
        milestones-completed: milestones-completed,
        challenges-joined: challenges-joined,
        rewards-earned: rewards-earned,
        activity-score: activity-score,
        period-start: period-start,
        period-end: period-end
      }
    )
    
    (ok activity-score)
  )
)

;; Private function to calculate rank tier based on score
(define-private (calculate-rank-tier (score uint))
  (if (>= score u1000)
    "Legend"
    (if (>= score u500)
      "Champion"
      (if (>= score u250)
        "Expert"
        (if (>= score u100)
          "Advanced"
          (if (>= score u50)
            "Intermediate"
            "Beginner")))))
)

;; Private function to calculate completion rate
(define-private (calculate-completion-rate-simple (challenges-won uint) (total-days uint))
  (if (> total-days u0)
    (* (/ challenges-won total-days) u100)
    u0)
)

;; Private function to add reputation points
(define-private (add-reputation-points (user principal) (points uint))
  (let
    (
      (current-rep (unwrap! (map-get? user-reputation user) ERR_USER_NOT_FOUND))
      (new-score (+ (get reputation-score current-rep) points))
    )
    
    (map-set user-reputation user
      (merge current-rep { reputation-score: new-score })
    )
    
    (ok new-score)
  )
)



;; Private function to calculate activity score
(define-private (calculate-activity-score 
  (milestones-completed uint)
  (challenges-joined uint) 
  (rewards-earned uint))
  (+ (* milestones-completed u5) (+ (* challenges-joined u10) (/ rewards-earned u1000000)))
)

;; Read-only functions

(define-read-only (get-user-reputation (user principal))
  (map-get? user-reputation user)
)

(define-read-only (get-leaderboard-entry (season uint) (rank uint))
  (map-get? season-leaderboard { season: season, rank: rank })
)

(define-read-only (get-user-achievements-by-id (user principal) (achievement-id uint))
  (map-get? user-achievements { user: user, achievement-id: achievement-id })
)

(define-read-only (get-user-performance-period (user principal) (period uint))
  (map-get? user-performance-periods { user: user, period: period })
)

(define-read-only (get-current-season)
  (var-get leaderboard-season)
)

(define-read-only (get-total-ranked-users)
  (var-get total-ranked-users)
)

(define-read-only (get-season-duration)
  (var-get season-duration)
)

(define-read-only (get-global-stat (stat-name (string-ascii 30)))
  (default-to u0 (map-get? global-stats stat-name))
)

;; Calculate user's overall ranking position
(define-read-only (get-user-global-rank (user principal))
  (let
    (
      (user-rep (map-get? user-reputation user))
    )
    (match user-rep
      rep (some (get reputation-score rep))
      none)
  )
)

;; Get top N users from current season (simplified)
(define-read-only (get-top-users (limit uint))
  (var-get total-ranked-users)
)
