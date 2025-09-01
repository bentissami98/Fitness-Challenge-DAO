;; Team Formation Contract
;; Enables users to form teams and participate in collaborative fitness challenges

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_TEAM_NOT_FOUND (err u301))
(define-constant ERR_ALREADY_MEMBER (err u302))
(define-constant ERR_TEAM_FULL (err u303))
(define-constant ERR_NOT_TEAM_MEMBER (err u304))
(define-constant ERR_NOT_TEAM_CAPTAIN (err u305))
(define-constant ERR_INVITATION_NOT_FOUND (err u306))
(define-constant ERR_TEAM_ALREADY_IN_CHALLENGE (err u307))
(define-constant ERR_INSUFFICIENT_MEMBERS (err u308))

;; Data variables
(define-data-var team-counter uint u0)
(define-data-var total-active-teams uint u0)

;; Team information storage
(define-map teams
  uint
  {
    name: (string-ascii 50),
    description: (string-ascii 200),
    captain: principal,
    created-block: uint,
    max-members: uint,
    current-members: uint,
    team-score: uint,
    challenges-completed: uint,
    is-active: bool
  }
)

;; Team membership tracking
(define-map team-members
  { team-id: uint, member: principal }
  {
    joined-block: uint,
    role: (string-ascii 20),
    individual-score: uint,
    challenges-participated: uint,
    is-active: bool
  }
)

;; Team invitations system
(define-map team-invitations
  { team-id: uint, invitee: principal }
  {
    invited-by: principal,
    invited-block: uint,
    message: (string-ascii 100),
    is-pending: bool
  }
)

;; Team challenge participation
(define-map team-challenge-participation
  { team-id: uint, challenge-id: uint }
  {
    joined-block: uint,
    team-milestones-completed: uint,
    team-stake-contributed: uint,
    collective-reward: uint,
    is-active: bool
  }
)

;; Create a new fitness team
(define-public (create-team 
  (name (string-ascii 50))
  (description (string-ascii 200))
  (max-members uint))
  (let
    (
      (team-id (+ (var-get team-counter) u1))
    )
    (asserts! (and (> max-members u1) (<= max-members u10)) ERR_UNAUTHORIZED)
    
    (map-set teams team-id
      {
        name: name,
        description: description,
        captain: tx-sender,
        created-block: stacks-block-height,
        max-members: max-members,
        current-members: u1,
        team-score: u0,
        challenges-completed: u0,
        is-active: true
      }
    )
    
    (map-set team-members { team-id: team-id, member: tx-sender }
      {
        joined-block: stacks-block-height,
        role: "Captain",
        individual-score: u0,
        challenges-participated: u0,
        is-active: true
      }
    )
    
    (var-set team-counter team-id)
    (var-set total-active-teams (+ (var-get total-active-teams) u1))
    (ok team-id)
  )
)

;; Send invitation to join team
(define-public (invite-to-team 
  (team-id uint)
  (invitee principal)
  (message (string-ascii 100)))
  (let
    (
      (team (unwrap! (map-get? teams team-id) ERR_TEAM_NOT_FOUND))
      (member-check (map-get? team-members { team-id: team-id, member: tx-sender }))
    )
    (asserts! (get is-active team) ERR_TEAM_NOT_FOUND)
    (asserts! (is-some member-check) ERR_NOT_TEAM_MEMBER)
    (asserts! (< (get current-members team) (get max-members team)) ERR_TEAM_FULL)
    (asserts! (is-none (map-get? team-members { team-id: team-id, member: invitee })) ERR_ALREADY_MEMBER)
    
    (map-set team-invitations { team-id: team-id, invitee: invitee }
      {
        invited-by: tx-sender,
        invited-block: stacks-block-height,
        message: message,
        is-pending: true
      }
    )
    (ok true)
  )
)

;; Accept team invitation
(define-public (accept-team-invitation (team-id uint))
  (let
    (
      (team (unwrap! (map-get? teams team-id) ERR_TEAM_NOT_FOUND))
      (invitation (unwrap! (map-get? team-invitations { team-id: team-id, invitee: tx-sender }) ERR_INVITATION_NOT_FOUND))
    )
    (asserts! (get is-active team) ERR_TEAM_NOT_FOUND)
    (asserts! (get is-pending invitation) ERR_INVITATION_NOT_FOUND)
    (asserts! (< (get current-members team) (get max-members team)) ERR_TEAM_FULL)
    (asserts! (is-none (map-get? team-members { team-id: team-id, member: tx-sender })) ERR_ALREADY_MEMBER)
    
    ;; Add user to team
    (map-set team-members { team-id: team-id, member: tx-sender }
      {
        joined-block: stacks-block-height,
        role: "Member",
        individual-score: u0,
        challenges-participated: u0,
        is-active: true
      }
    )
    
    ;; Update team member count
    (map-set teams team-id
      (merge team { current-members: (+ (get current-members team) u1) })
    )
    
    ;; Mark invitation as accepted
    (map-set team-invitations { team-id: team-id, invitee: tx-sender }
      (merge invitation { is-pending: false })
    )
    
    (ok true)
  )
)

;; Team joins a challenge collectively
(define-public (join-challenge-as-team (team-id uint) (challenge-id uint))
  (let
    (
      (team (unwrap! (map-get? teams team-id) ERR_TEAM_NOT_FOUND))
      (member-check (map-get? team-members { team-id: team-id, member: tx-sender }))
    )
    (asserts! (get is-active team) ERR_TEAM_NOT_FOUND)
    (asserts! (is-some member-check) ERR_NOT_TEAM_MEMBER)
    (asserts! (>= (get current-members team) u2) ERR_INSUFFICIENT_MEMBERS)
    (asserts! (is-none (map-get? team-challenge-participation { team-id: team-id, challenge-id: challenge-id })) ERR_TEAM_ALREADY_IN_CHALLENGE)
    
    (map-set team-challenge-participation { team-id: team-id, challenge-id: challenge-id }
      {
        joined-block: stacks-block-height,
        team-milestones-completed: u0,
        team-stake-contributed: u0,
        collective-reward: u0,
        is-active: true
      }
    )
    (ok true)
  )
)

;; Record team milestone completion
(define-public (complete-team-milestone
  (team-id uint)
  (challenge-id uint)
  (milestone-count uint))
  (let
    (
      (team (unwrap! (map-get? teams team-id) ERR_TEAM_NOT_FOUND))
      (member-check (unwrap! (map-get? team-members { team-id: team-id, member: tx-sender }) ERR_NOT_TEAM_MEMBER))
      (participation (unwrap! (map-get? team-challenge-participation { team-id: team-id, challenge-id: challenge-id }) ERR_TEAM_NOT_FOUND))
    )
    (asserts! (get is-active team) ERR_TEAM_NOT_FOUND)
    (asserts! (get is-active member-check) ERR_NOT_TEAM_MEMBER)
    (asserts! (get is-active participation) ERR_TEAM_NOT_FOUND)
    
    ;; Update team challenge progress
    (map-set team-challenge-participation { team-id: team-id, challenge-id: challenge-id }
      (merge participation { 
        team-milestones-completed: (+ (get team-milestones-completed participation) milestone-count)
      })
    )
    
    ;; Update individual member score
    (map-set team-members { team-id: team-id, member: tx-sender }
      (merge member-check { 
        individual-score: (+ (get individual-score member-check) (* milestone-count u5)),
        challenges-participated: (+ (get challenges-participated member-check) u1)
      })
    )
    
    ;; Update team score
    (map-set teams team-id
      (merge team { team-score: (+ (get team-score team) (* milestone-count u5)) })
    )
    
    (ok true)
  )
)

;; Leave team (members can leave, captains transfer leadership)
(define-public (leave-team (team-id uint) (new-captain (optional principal)))
  (let
    (
      (team (unwrap! (map-get? teams team-id) ERR_TEAM_NOT_FOUND))
      (member-check (unwrap! (map-get? team-members { team-id: team-id, member: tx-sender }) ERR_NOT_TEAM_MEMBER))
      (is-captain (is-eq (get captain team) tx-sender))
    )
    (asserts! (get is-active team) ERR_TEAM_NOT_FOUND)
    (asserts! (get is-active member-check) ERR_NOT_TEAM_MEMBER)
    
    ;; If captain is leaving, handle succession
    (if is-captain
      (begin
        (asserts! (is-some new-captain) ERR_UNAUTHORIZED)
        (let ((successor (unwrap-panic new-captain)))
          (asserts! (is-some (map-get? team-members { team-id: team-id, member: successor })) ERR_NOT_TEAM_MEMBER)
          (map-set teams team-id (merge team { captain: successor }))
          (map-set team-members { team-id: team-id, member: successor }
            (merge (unwrap-panic (map-get? team-members { team-id: team-id, member: successor })) 
                   { role: "Captain" }))
        )
      )
      true
    )
    
    ;; Remove member from team
    (map-set team-members { team-id: team-id, member: tx-sender }
      (merge member-check { is-active: false })
    )
    
    ;; Update team member count
    (map-set teams team-id
      (merge team { current-members: (- (get current-members team) u1) })
    )
    
    (ok true)
  )
)

;; Read-only functions

(define-read-only (get-team (team-id uint))
  (map-get? teams team-id)
)

(define-read-only (get-team-member (team-id uint) (member principal))
  (map-get? team-members { team-id: team-id, member: member })
)

(define-read-only (get-team-invitation (team-id uint) (invitee principal))
  (map-get? team-invitations { team-id: team-id, invitee: invitee })
)

(define-read-only (get-team-challenge-participation (team-id uint) (challenge-id uint))
  (map-get? team-challenge-participation { team-id: team-id, challenge-id: challenge-id })
)

(define-read-only (get-total-teams)
  (var-get team-counter)
)

(define-read-only (get-total-active-teams)
  (var-get total-active-teams)
)

(define-read-only (is-team-member (team-id uint) (user principal))
  (match (map-get? team-members { team-id: team-id, member: user })
    member (get is-active member)
    false)
)

(define-read-only (get-team-leaderboard-rank (team-id uint))
  (match (map-get? teams team-id)
    team (some (get team-score team))
    none)
)
