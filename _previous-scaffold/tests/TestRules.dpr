program TestRules;

{ Console tests for NsRules. Expected values are worked out by hand in the
  comments next to each check, not computed by the code under test. }

{$IFDEF FPC}{$MODE DELPHI}{$H+}{$ENDIF}
{$APPTYPE CONSOLE}

uses
  SysUtils,
{$IFDEF FPC}
  NsTestKit, NsMoney, NsRules;
{$ELSE}
  NsTestKit in 'NsTestKit.pas',
  NsMoney in '..\src\NsMoney.pas',
  NsRules in '..\src\NsRules.pas';
{$ENDIF}

function MakeInput(Limit, Deduct: TCents; const Construction, Flood: string;
  YearBuilt: Integer): TPremiumInput;
begin
  Result.CoverageLimit := Limit;
  Result.Deductible := Deduct;
  Result.ConstructionClass := Construction;
  Result.FloodZone := Flood;
  Result.YearBuilt := YearBuilt;
  Result.CurrentYear := 2005;
end;

procedure RaiseLowLimit;
begin
  RatePolicy(MakeInput(4999999, 100000, 'MASONRY', 'X', 1990));
end;

procedure RaiseUnknownConstruction;
begin
  RatePolicy(MakeInput(20000000, 100000, 'STEEL', 'X', 1990));
end;

procedure RaiseBadDeductible;
begin
  RatePolicy(MakeInput(20000000, 75000, 'MASONRY', 'X', 1990));
end;

procedure RaiseBadFloodZone;
begin
  RatePolicy(MakeInput(20000000, 100000, 'MASONRY', 'B', 1990));
end;

procedure RaiseFutureYear;
begin
  RatePolicy(MakeInput(20000000, 100000, 'MASONRY', 'X', 2010));
end;

function CountForRole(const Role: string): Integer;
var
  I: Integer;
  R, A: string;
begin
  Result := 0;
  for I := 0 to PERMISSION_COUNT - 1 do
  begin
    PermissionAt(I, R, A);
    if R = Role then
      Inc(Result);
  end;
end;

procedure TestRoles;
begin
  BeginSuite('Role permissions');
  Check(CanPerform(ROLE_ADMIN, ACT_USER_ADMIN), 'admin manages users');
  Check(not CanPerform(ROLE_VIEWER, ACT_CUSTOMER_WRITE), 'viewer cannot write');
  Check(CanPerform(ROLE_VIEWER, ACT_REPORT_VIEW), 'viewer can read reports');
  Check(not CanPerform(ROLE_BILLING, ACT_CLAIM_PAY), 'billing cannot pay claims');
  Check(CanPerform(ROLE_CLAIMS, ACT_CLAIM_PAY), 'claims can pay claims');
  Check(CanPerform(ROLE_CLAIMS, ACT_CLAIM_APPROVE), 'claims can approve');
  Check(not CanPerform('ROOT', ACT_USER_ADMIN), 'unknown role gets nothing');
  Check(not CanPerform('', ACT_REPORT_VIEW), 'blank role gets nothing');
  Check(not CanPerform(ROLE_ADMIN, 'NO_SUCH_ACTION'), 'admin gets only the listed actions');
  Check(not CanPerform(ROLE_ADMIN, ''), 'blank action gets nothing');

  { Rows per role, counted by hand from the comments in database\08-reference.sql:
    ADMIN 25, UNDERWRITER 11, CLAIMS 11, BILLING 8, AGENT 5, VIEWER 2, BATCH 2 = 64. }
  CheckEquals(25, CountForRole(ROLE_ADMIN), 'admin permission count');
  CheckEquals(11, CountForRole(ROLE_UNDERWRITER), 'underwriter permission count');
  CheckEquals(11, CountForRole(ROLE_CLAIMS), 'claims permission count');
  CheckEquals(8, CountForRole(ROLE_BILLING), 'billing permission count');
  CheckEquals(5, CountForRole(ROLE_AGENT), 'agent permission count');
  CheckEquals(2, CountForRole(ROLE_VIEWER), 'viewer permission count');
  CheckEquals(2, CountForRole(ROLE_BATCH), 'batch permission count');

  { Actions that were missing from the first version of CanPerform. }
  Check(CanPerform(ROLE_UNDERWRITER, ACT_REFERRAL_DECIDE), 'underwriter decides referrals');
  Check(CanPerform(ROLE_UNDERWRITER, ACT_POLICY_ENDORSE), 'underwriter endorses');
  Check(CanPerform(ROLE_UNDERWRITER, ACT_POLICY_RENEW), 'underwriter renews');
  Check(not CanPerform(ROLE_AGENT, ACT_POLICY_BIND), 'agent cannot bind');
  Check(not CanPerform(ROLE_AGENT, ACT_DOCUMENT_WRITE), 'agent cannot add documents');
  Check(not CanPerform(ROLE_AGENT, ACT_TASK_WRITE), 'agent cannot add tasks');
  Check(CanPerform(ROLE_AGENT, ACT_COMMISSION_VIEW), 'agent sees commissions');
  Check(CanPerform(ROLE_CLAIMS, ACT_CLAIM_RESERVE), 'claims sets reserves');
  Check(CanPerform(ROLE_CLAIMS, ACT_CLAIM_STATUS), 'claims changes status');
  Check(CanPerform(ROLE_CLAIMS, ACT_CLAIM_RECOVER), 'claims records recoveries');
  Check(not CanPerform(ROLE_CLAIMS, ACT_POLICY_QUOTE), 'claims cannot quote');
  Check(CanPerform(ROLE_BILLING, ACT_PLAN_CREATE), 'billing creates plans');
  Check(not CanPerform(ROLE_UNDERWRITER, ACT_PLAN_CREATE), 'underwriter cannot create plans');
  Check(CanPerform(ROLE_BATCH, ACT_BATCH_RUN), 'batch account runs jobs');
  Check(not CanPerform(ROLE_BATCH, ACT_REPORT_VIEW), 'batch account reads nothing else');
  Check(not CanPerform(ROLE_VIEWER, ACT_BATCH_RUN), 'viewer cannot run jobs');
  Check(CanPerform(ROLE_ADMIN, ACT_CONFIG_ADMIN), 'admin sets the business date');
  Check(not CanPerform(ROLE_UNDERWRITER, ACT_USER_ADMIN), 'underwriter cannot manage users');
end;

procedure TestClaimStatus;
begin
  BeginSuite('Claim status transitions');
  Check(CanChangeClaimStatus(CLM_OPEN, CLM_SETTLED), 'open settles');
  Check(CanChangeClaimStatus(CLM_OPEN, CLM_DENIED), 'open can be denied');
  Check(CanChangeClaimStatus(CLM_OPEN, CLM_FRAUD_HOLD), 'open can be held');
  Check(CanChangeClaimStatus(CLM_FRAUD_HOLD, CLM_OPEN), 'hold can be released');
  Check(CanChangeClaimStatus(CLM_FRAUD_HOLD, CLM_DENIED), 'hold can be denied');
  Check(CanChangeClaimStatus(CLM_SETTLED, CLM_CLOSED), 'settled closes');
  Check(not CanChangeClaimStatus(CLM_FRAUD_HOLD, CLM_SETTLED), 'hold cannot settle directly');
  Check(not CanChangeClaimStatus(CLM_FRAUD_HOLD, CLM_CLOSED), 'hold cannot close directly');
  Check(not CanChangeClaimStatus(CLM_OPEN, CLM_CLOSED), 'open cannot close directly');
  Check(not CanChangeClaimStatus(CLM_SETTLED, CLM_OPEN), 'settled cannot reopen');
  Check(not CanChangeClaimStatus(CLM_SETTLED, CLM_DENIED), 'settled cannot be denied');
  Check(not CanChangeClaimStatus(CLM_CLOSED, CLM_OPEN), 'closed is final');
  Check(not CanChangeClaimStatus(CLM_DENIED, CLM_OPEN), 'denied is final');
  Check(not CanChangeClaimStatus(CLM_OPEN, CLM_OPEN), 'no move to the same status');
  Check(not CanChangeClaimStatus('BOGUS', CLM_OPEN), 'unknown status has no moves');
end;

procedure TestPolicyStatus;
begin
  BeginSuite('Policy status transitions');
  Check(CanChangePolicyStatus(POL_QUOTED, POL_BOUND), 'quote binds');
  Check(CanChangePolicyStatus(POL_QUOTED, POL_REFERRED), 'quote refers');
  Check(CanChangePolicyStatus(POL_REFERRED, POL_BOUND), 'referral approved');
  Check(CanChangePolicyStatus(POL_BOUND, POL_CANCELLED), 'bound cancels');
  Check(CanChangePolicyStatus(POL_CANCELLED, POL_BOUND), 'cancelled reinstates');
  Check(not CanChangePolicyStatus(POL_QUOTED, POL_CANCELLED), 'quote cannot cancel');
  Check(not CanChangePolicyStatus(POL_DECLINED, POL_BOUND), 'declined is final');
  Check(not CanChangePolicyStatus(POL_EXPIRED, POL_BOUND), 'expired is final');
  Check(not CanChangePolicyStatus(POL_BOUND, POL_QUOTED), 'bound cannot go back to quote');
end;

procedure TestRating;
var
  R: TPremiumResult;
begin
  BeginSuite('Rating');
  { Base = 200,000.00 * 320 / 100000 = 640.00.
    Masonry 1.00, zone X 1.00, built 1990 (15 years, no age factor),
    1000 deductible 0.95  ->  640.00 * 0.95 = 608.00 }
  R := RatePolicy(MakeInput(20000000, 100000, 'MASONRY', 'X', 1990));
  CheckEquals(60800, R.Premium, 'masonry, zone X, new, 1000 deductible');

  { Frame 1.25 -> 800.00 ; zone A 1.40 -> 1120.00 ; built 1930 (75 years)
    age 1.10 -> 1232.00 ; 500 deductible 1.00 -> 1232.00 }
  R := RatePolicy(MakeInput(20000000, 50000, 'FRAME', 'A', 1930));
  CheckEquals(123200, R.Premium, 'frame, zone A, old, 500 deductible');

  { Fire resistive 0.85 -> 544.00 ; 5000 deductible 0.80 -> 435.20 }
  R := RatePolicy(MakeInput(20000000, 500000, 'FIRE_RESISTIVE', 'X', 2003));
  CheckEquals(43520, R.Premium, 'fire resistive, 5000 deductible');

  { Smallest allowed limit, 50,000.00: base 160.00 ; 0.85 -> 136.00 ;
    0.80 -> 108.80 }
  R := RatePolicy(MakeInput(5000000, 500000, 'FIRE_RESISTIVE', 'X', 2003));
  CheckEquals(10880, R.Premium, 'smallest limit, fire resistive, 5000 deductible');
  Check(Pos('construction=8500', R.Breakdown) > 0, 'breakdown records the factors');
end;

procedure TestRatingRejects;
begin
  BeginSuite('Rating input validation');
  CheckRaises('limit below minimum', RaiseLowLimit);
  CheckRaises('unknown construction', RaiseUnknownConstruction);
  CheckRaises('deductible 750 not allowed', RaiseBadDeductible);
  CheckRaises('zone B not allowed', RaiseBadFloodZone);
  CheckRaises('future year built', RaiseFutureYear);
end;

procedure TestReferral;
begin
  BeginSuite('Underwriting referral');
  CheckEquals('', UnderwritingReferralReason(MakeInput(20000000, 100000, 'MASONRY', 'X', 1990)),
    'ordinary risk is not referred');
  Check(UnderwritingReferralReason(MakeInput(100000001, 100000, 'MASONRY', 'X', 1990)) <> '',
    'coverage above 1,000,000.00 is referred');
  Check(UnderwritingReferralReason(MakeInput(20000000, 100000, 'FRAME', 'X', 1950)) <> '',
    'old frame is referred');
  Check(UnderwritingReferralReason(MakeInput(60000000, 100000, 'MASONRY', 'A', 1990)) <> '',
    'zone A above 500,000.00 is referred');
  CheckEquals('', UnderwritingReferralReason(MakeInput(40000000, 100000, 'MASONRY', 'A', 1990)),
    'zone A at 400,000.00 is not referred');
end;

procedure TestClaims;
begin
  BeginSuite('Claim payments and reserves');
  CheckEquals('', ValidateClaimPayment(10000, 50000, 0, CLM_OPEN), 'valid payment');
  Check(ValidateClaimPayment(0, 50000, 0, CLM_OPEN) <> '', 'zero payment rejected');
  Check(ValidateClaimPayment(-100, 50000, 0, CLM_OPEN) <> '', 'negative payment rejected');
  Check(ValidateClaimPayment(10000, 50000, 45000, CLM_OPEN) <> '', 'over claimed amount rejected');
  CheckEquals('', ValidateClaimPayment(5000, 50000, 45000, CLM_OPEN), 'exact remaining allowed');
  { The third argument is PAID plus PENDING, as SP_CLAIM_PAY counts it: 30000
    paid and 15000 waiting for approval leave 5000 of a 50000 claim. }
  Check(ValidateClaimPayment(5001, 50000, 45000, CLM_OPEN) <> '', 'pending payments use up the claim');
  Check(ValidateClaimPayment(1000, 50000, 0, CLM_FRAUD_HOLD) <> '', 'fraud hold blocks payment');
  Check(ValidateClaimPayment(1000, 50000, 0, CLM_DENIED) <> '', 'denied claim blocks payment');
  Check(not ClaimPaymentNeedsApproval(500000), 'exactly the limit needs no approval');
  Check(ClaimPaymentNeedsApproval(500001), 'one cent over the limit needs approval');
  CheckEquals('', ValidateReserve(20000, 50000, 10000), 'reserve within unpaid amount');
  Check(ValidateReserve(40001, 50000, 10000) <> '', 'reserve above unpaid amount rejected');
  Check(ValidateReserve(-1, 50000, 0) <> '', 'negative reserve rejected');
end;

procedure TestBilling;
begin
  BeginSuite('Invoices and refunds');
  CheckEquals('', ValidateInvoicePayment(10000, 30000, 10000), 'partial payment');
  Check(ValidateInvoicePayment(20001, 30000, 10000) <> '', 'overpayment rejected');
  Check(ValidateInvoicePayment(0, 30000, 0) <> '', 'zero payment rejected');
  CheckEquals(INV_PAID, InvoiceStatusAfterPayment(30000, 30000, EncodeDate(2005, 1, 10),
    EncodeDate(2005, 2, 1), INV_OPEN), 'settled invoice is paid even when late');
  CheckEquals(INV_OVERDUE, InvoiceStatusAfterPayment(30000, 10000, EncodeDate(2005, 1, 10),
    EncodeDate(2005, 2, 1), INV_OPEN), 'partly paid and past due is overdue');
  CheckEquals(INV_OPEN, InvoiceStatusAfterPayment(30000, 10000, EncodeDate(2005, 3, 10),
    EncodeDate(2005, 2, 1), INV_OPEN), 'partly paid and not yet due stays open');
  CheckEquals(INV_VOID, InvoiceStatusAfterPayment(30000, 0, EncodeDate(2005, 3, 10),
    EncodeDate(2005, 2, 1), INV_VOID), 'void stays void');
  CheckEquals('', ValidateRefund(5000, 30000), 'refund within paid amount');
  Check(ValidateRefund(30001, 30000) <> '', 'refund above paid amount rejected');
  Check(ValidateRefund(0, 30000) <> '', 'zero refund rejected');
end;

procedure TestPasswords;
begin
  BeginSuite('Password policy and lockout');
  CheckEquals('', ValidatePasswordPolicy('Demo-Pass-2005', 'agent01'), 'valid password');
  Check(ValidatePasswordPolicy('Short1', 'agent01') <> '', 'short password rejected');
  Check(ValidatePasswordPolicy('onlyletters', 'agent01') <> '', 'no digit rejected');
  Check(ValidatePasswordPolicy('1234567890', 'agent01') <> '', 'no letter rejected');
  Check(ValidatePasswordPolicy('Agent01-Pass', 'agent01') <> '', 'contains username rejected');
  Check(not ShouldLockAccount(MAX_FAILED_LOGINS - 1), 'below limit not locked');
  Check(ShouldLockAccount(MAX_FAILED_LOGINS), 'at limit locked');
end;

procedure TestCsvAndDates;
begin
  BeginSuite('CSV escaping and dates');
  CheckEquals('plain', CsvField('plain'), 'plain field unchanged');
  CheckEquals('"Smith, John"', CsvField('Smith, John'), 'comma is quoted');
  CheckEquals('"say ""hi"""', CsvField('say "hi"'), 'quotes are doubled');
  CheckEquals('"line1' + #10 + 'line2"', CsvField('line1' + #10 + 'line2'), 'newline is quoted');
  CheckEquals('', CsvField(''), 'empty field');
  CheckEquals('2005-09-30', IsoDate(EncodeDate(2005, 9, 30)), 'ISO date');
  CheckEquals(0, WholeYearsBetween(2010, 2005), 'negative age clamps to zero');
  CheckEquals(75, WholeYearsBetween(1930, 2005), 'years between');
end;

begin
  TestRoles;
  TestPolicyStatus;
  TestClaimStatus;
  TestRating;
  TestRatingRejects;
  TestReferral;
  TestClaims;
  TestBilling;
  TestPasswords;
  TestCsvAndDates;
  Halt(TestExitCode);
end.
