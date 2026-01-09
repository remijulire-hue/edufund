;; EduFund - On-Chain Student Loans DAO
;; A decentralized platform for peer-funded education financing

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-invalid-amount (err u105))
(define-constant err-loan-not-approved (err u106))
(define-constant err-loan-not-active (err u107))
(define-constant err-already-voted (err u108))
(define-constant err-invalid-status (err u109))
(define-constant err-repayment-complete (err u110))
(define-constant err-funding-complete (err u111))
(define-constant err-invalid-parameters (err u112))

;; Loan status constants
(define-constant status-pending u0)
(define-constant status-approved u1)
(define-constant status-funded u2)
(define-constant status-active u3)
(define-constant status-completed u4)
(define-constant status-defaulted u5)
(define-constant status-rejected u6)

;; Data Variables
(define-data-var loan-id-nonce uint u0)
(define-data-var total-loans-funded uint u0)
(define-data-var total-amount-disbursed uint u0)
(define-data-var dao-treasury uint u0)
(define-data-var minimum-credit-score uint u500)
(define-data-var platform-fee-percentage uint u2)

;; Data Maps

;; Loan Request Structure
(define-map loans
  { loan-id: uint }
  {
    borrower: principal,
    amount-requested: uint,
    amount-funded: uint,
    interest-rate: uint,
    duration-blocks: uint,
    purpose: (string-ascii 256),
    status: uint,
    votes-for: uint,
    votes-against: uint,
    created-at: uint,
    funded-at: uint,
    amount-repaid: uint,
    total-amount-due: uint,
    installments-paid: uint,
    total-installments: uint
  }
)

;; Funder contributions tracking
(define-map loan-funders
  { loan-id: uint, funder: principal }
  { amount: uint, funded-at: uint }
)

;; User credit scores and reputation
(define-map user-credit
  { user: principal }
  {
    credit-score: uint,
    loans-taken: uint,
    loans-repaid: uint,
    total-borrowed: uint,
    total-repaid: uint,
    defaults: uint,
    on-time-payments: uint,
    late-payments: uint
  }
)

;; Voting records
(define-map loan-votes
  { loan-id: uint, voter: principal }
  { vote: bool, voted-at: uint }
)

;; User participation in DAO
(define-map dao-members
  { member: principal }
  {
    total-funded: uint,
    total-votes: uint,
    voting-power: uint,
    joined-at: uint
  }
)

;; Repayment schedule tracking
(define-map repayment-records
  { loan-id: uint, installment-number: uint }
  {
    amount: uint,
    paid-at: uint,
    paid-by: principal
  }
)

;; Read-only functions

(define-read-only (get-loan (loan-id uint))
  (map-get? loans { loan-id: loan-id })
)

(define-read-only (get-user-credit (user principal))
  (default-to
    {
      credit-score: u500,
      loans-taken: u0,
      loans-repaid: u0,
      total-borrowed: u0,
      total-repaid: u0,
      defaults: u0,
      on-time-payments: u0,
      late-payments: u0
    }
    (map-get? user-credit { user: user })
  )
)

(define-read-only (get-funder-contribution (loan-id uint) (funder principal))
  (map-get? loan-funders { loan-id: loan-id, funder: funder })
)

(define-read-only (get-dao-member (member principal))
  (map-get? dao-members { member: member })
)

(define-read-only (get-loan-vote (loan-id uint) (voter principal))
  (map-get? loan-votes { loan-id: loan-id, voter: voter })
)

(define-read-only (get-repayment-record (loan-id uint) (installment-number uint))
  (map-get? repayment-records { loan-id: loan-id, installment-number: installment-number })
)

(define-read-only (get-dao-treasury)
  (var-get dao-treasury)
)

(define-read-only (get-total-loans-funded)
  (var-get total-loans-funded)
)

(define-read-only (get-total-amount-disbursed)
  (var-get total-amount-disbursed)
)

(define-read-only (get-minimum-credit-score)
  (var-get minimum-credit-score)
)

(define-read-only (calculate-total-repayment (amount uint) (interest-rate uint))
  (let
    (
      (interest-amount (/ (* amount interest-rate) u100))
    )
    (+ amount interest-amount)
  )
)

(define-read-only (calculate-installment-amount (loan-id uint))
  (let
    (
      (loan (unwrap! (get-loan loan-id) (err err-not-found)))
      (total-due (get total-amount-due loan))
      (total-installments (get total-installments loan))
    )
    (ok (/ total-due total-installments))
  )
)

;; Public functions

;; Create a new loan request
(define-public (create-loan-request
    (amount uint)
    (interest-rate uint)
    (duration-blocks uint)
    (purpose (string-ascii 256))
    (total-installments uint)
  )
  (let
    (
      (new-loan-id (+ (var-get loan-id-nonce) u1))
      (user-credit-data (get-user-credit tx-sender))
      (total-due (calculate-total-repayment amount interest-rate))
    )
    ;; Validate parameters
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (> duration-blocks u0) err-invalid-parameters)
    (asserts! (> total-installments u0) err-invalid-parameters)
    (asserts! (<= interest-rate u50) err-invalid-parameters)
    (asserts! (>= (get credit-score user-credit-data) (var-get minimum-credit-score)) err-unauthorized)
    
    ;; Create loan record
    (map-set loans
      { loan-id: new-loan-id }
      {
        borrower: tx-sender,
        amount-requested: amount,
        amount-funded: u0,
        interest-rate: interest-rate,
        duration-blocks: duration-blocks,
        purpose: purpose,
        status: status-pending,
        votes-for: u0,
        votes-against: u0,
        created-at: stacks-block-height,
        funded-at: u0,
        amount-repaid: u0,
        total-amount-due: total-due,
        installments-paid: u0,
        total-installments: total-installments
      }
    )
    
    ;; Update nonce
    (var-set loan-id-nonce new-loan-id)
    
    ;; Update user credit record
    (map-set user-credit
      { user: tx-sender }
      (merge user-credit-data { loans-taken: (+ (get loans-taken user-credit-data) u1) })
    )
    
    (ok new-loan-id)
  )
)

;; Vote on a loan request
(define-public (vote-on-loan (loan-id uint) (vote-for bool))
  (let
    (
      (loan (unwrap! (get-loan loan-id) err-not-found))
      (existing-vote (get-loan-vote loan-id tx-sender))
      (member-data (get-dao-member tx-sender))
      (voting-power (default-to u1 (get voting-power (get-dao-member tx-sender))))
    )
    ;; Check loan is in pending status
    (asserts! (is-eq (get status loan) status-pending) err-invalid-status)
    
    ;; Check user hasn't voted
    (asserts! (is-none existing-vote) err-already-voted)
    
    ;; Record vote
    (map-set loan-votes
      { loan-id: loan-id, voter: tx-sender }
      { vote: vote-for, voted-at: stacks-block-height }
    )
    
    ;; Update loan vote counts
    (if vote-for
      (map-set loans
        { loan-id: loan-id }
        (merge loan { votes-for: (+ (get votes-for loan) voting-power) })
      )
      (map-set loans
        { loan-id: loan-id }
        (merge loan { votes-against: (+ (get votes-against loan) voting-power) })
      )
    )
    
    ;; Update member voting record
    (match member-data
      member-info
        (map-set dao-members
          { member: tx-sender }
          (merge member-info { total-votes: (+ (get total-votes member-info) u1) })
        )
      (map-set dao-members
        { member: tx-sender }
        {
          total-funded: u0,
          total-votes: u1,
          voting-power: u1,
          joined-at: stacks-block-height
        }
      )
    )
    
    (ok true)
  )
)

;; Approve loan (after voting)
(define-public (approve-loan (loan-id uint))
  (let
    (
      (loan (unwrap! (get-loan loan-id) err-not-found))
    )
    ;; Only contract owner or if votes-for > votes-against
    (asserts! (or
      (is-eq tx-sender contract-owner)
      (> (get votes-for loan) (get votes-against loan))
    ) err-unauthorized)
    
    (asserts! (is-eq (get status loan) status-pending) err-invalid-status)
    
    ;; Update loan status
    (map-set loans
      { loan-id: loan-id }
      (merge loan { status: status-approved })
    )
    
    (ok true)
  )
)

;; Reject loan
(define-public (reject-loan (loan-id uint))
  (let
    (
      (loan (unwrap! (get-loan loan-id) err-not-found))
    )
    ;; Only contract owner can reject
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status loan) status-pending) err-invalid-status)
    
    ;; Update loan status
    (map-set loans
      { loan-id: loan-id }
      (merge loan { status: status-rejected })
    )
    
    (ok true)
  )
)

;; Fund an approved loan
(define-public (fund-loan (loan-id uint) (amount uint))
  (let
    (
      (loan (unwrap! (get-loan loan-id) err-not-found))
      (existing-contribution (get-funder-contribution loan-id tx-sender))
      (new-amount-funded (+ (get amount-funded loan) amount))
      (member-data (get-dao-member tx-sender))
    )
    ;; Validate
    (asserts! (is-eq (get status loan) status-approved) err-loan-not-approved)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= new-amount-funded (get amount-requested loan)) err-funding-complete)
    
    ;; Transfer funds to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Record funder contribution
    (match existing-contribution
      contrib
        (map-set loan-funders
          { loan-id: loan-id, funder: tx-sender }
          { amount: (+ (get amount contrib) amount), funded-at: stacks-block-height }
        )
      (map-set loan-funders
        { loan-id: loan-id, funder: tx-sender }
        { amount: amount, funded-at: stacks-block-height }
      )
    )
    
    ;; Update loan funding status
    (map-set loans
      { loan-id: loan-id }
      (merge loan { amount-funded: new-amount-funded })
    )
    
    ;; Update DAO member record
    (match member-data
      member-info
        (map-set dao-members
          { member: tx-sender }
          (merge member-info {
            total-funded: (+ (get total-funded member-info) amount),
            voting-power: (+ (get voting-power member-info) u1)
          })
        )
      (map-set dao-members
        { member: tx-sender }
        {
          total-funded: amount,
          total-votes: u0,
          voting-power: u1,
          joined-at: stacks-block-height
        }
      )
    )
    
    ;; If fully funded, mark as funded and disburse
    (if (is-eq new-amount-funded (get amount-requested loan))
      (begin
        (map-set loans
          { loan-id: loan-id }
          (merge loan {
            amount-funded: new-amount-funded,
            status: status-active,
            funded-at: stacks-block-height
          })
        )
        (var-set total-loans-funded (+ (var-get total-loans-funded) u1))
        (var-set total-amount-disbursed (+ (var-get total-amount-disbursed) new-amount-funded))
        (try! (as-contract (stx-transfer? new-amount-funded tx-sender (get borrower loan))))
        (ok true)
      )
      (ok true)
    )
  )
)

;; Make a loan repayment
(define-public (make-repayment (loan-id uint) (amount uint))
  (let
    (
      (loan (unwrap! (get-loan loan-id) err-not-found))
      (user-credit-data (get-user-credit tx-sender))
      (new-amount-repaid (+ (get amount-repaid loan) amount))
      (installments-paid (get installments-paid loan))
      (next-installment (+ installments-paid u1))
    )
    ;; Validate
    (asserts! (is-eq tx-sender (get borrower loan)) err-unauthorized)
    (asserts! (is-eq (get status loan) status-active) err-loan-not-active)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= new-amount-repaid (get total-amount-due loan)) err-repayment-complete)
    
    ;; Transfer payment to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Record repayment
    (map-set repayment-records
      { loan-id: loan-id, installment-number: next-installment }
      {
        amount: amount,
        paid-at: stacks-block-height,
        paid-by: tx-sender
      }
    )
    
    ;; Update loan repayment status
    (let
      (
        (is-complete (is-eq new-amount-repaid (get total-amount-due loan)))
        (new-status (if is-complete status-completed status-active))
      )
      (map-set loans
        { loan-id: loan-id }
        (merge loan {
          amount-repaid: new-amount-repaid,
          installments-paid: next-installment,
          status: new-status
        })
      )
      
      ;; Update user credit on completion
      (if is-complete
        (begin
          (map-set user-credit
            { user: tx-sender }
            (merge user-credit-data {
              loans-repaid: (+ (get loans-repaid user-credit-data) u1),
              total-repaid: (+ (get total-repaid user-credit-data) new-amount-repaid),
              credit-score: (+ (get credit-score user-credit-data) u50),
              on-time-payments: (+ (get on-time-payments user-credit-data) u1)
            })
          )
          (ok true)
        )
        (begin
          (map-set user-credit
            { user: tx-sender }
            (merge user-credit-data {
              total-repaid: (+ (get total-repaid user-credit-data) amount),
              on-time-payments: (+ (get on-time-payments user-credit-data) u1)
            })
          )
          (ok true)
        )
      )
    )
  )
)

;; Mark loan as defaulted
(define-public (mark-loan-defaulted (loan-id uint))
  (let
    (
      (loan (unwrap! (get-loan loan-id) err-not-found))
      (borrower (get borrower loan))
      (user-credit-data (get-user-credit borrower))
      (deadline (+ (get funded-at loan) (get duration-blocks loan)))
    )
    ;; Only contract owner can mark as defaulted
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status loan) status-active) err-invalid-status)
    (asserts! (> stacks-block-height deadline) err-invalid-status)
    
    ;; Update loan status
    (map-set loans
      { loan-id: loan-id }
      (merge loan { status: status-defaulted })
    )
    
    ;; Penalize borrower credit score
    (map-set user-credit
      { user: borrower }
      (merge user-credit-data {
        defaults: (+ (get defaults user-credit-data) u1),
        credit-score: (if (> (get credit-score user-credit-data) u200)
          (- (get credit-score user-credit-data) u200)
          u0
        )
      })
    )
    
    (ok true)
  )
)

;; Admin function to update minimum credit score
(define-public (set-minimum-credit-score (new-score uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set minimum-credit-score new-score)
    (ok true)
  )
)

;; Admin function to update platform fee
(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u10) err-invalid-parameters)
    (var-set platform-fee-percentage new-fee)
    (ok true)
  )
)

;; Withdraw from DAO treasury
(define-public (withdraw-treasury (amount uint) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= amount (var-get dao-treasury)) err-insufficient-funds)
    (var-set dao-treasury (- (var-get dao-treasury) amount))
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (ok true)
  )
)

;; title: student-loans-dao
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

