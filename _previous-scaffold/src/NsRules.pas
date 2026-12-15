unit NsRules;

{ Business rules for the Northstar property-insurance demo. Pure Pascal:
  no VCL, no IBX, no file or network access, so it can be compiled and tested
  without Delphi. Money is TCents (Int64 minor units). Dates are TDate.

  The data layer and services call these functions before every write; the
  database constraints in database\01-schema.sql enforce the same limits
  independently. }

{$IFDEF FPC}{$MODE DELPHI}{$H+}{$ENDIF}

interface

uses
  NsMoney;

const
  { Roles held in APP_USER.ROLE_CODE }
  ROLE_ADMIN       = 'ADMIN';
  ROLE_UNDERWRITER = 'UNDERWRITER';
  ROLE_CLAIMS      = 'CLAIMS';
  ROLE_BILLING     = 'BILLING';
  ROLE_AGENT       = 'AGENT';
  ROLE_VIEWER      = 'VIEWER';
  ROLE_BATCH       = 'BATCH';

  { Actions checked by CanPerform. These are the same 25 action codes that
    database\08-reference.sql grants in ROLE_PERMISSION; scripts\check-role-parity.py
    compares the two lists. }
  ACT_SESSION_USE     = 'SESSION_USE';
  ACT_USER_ADMIN      = 'USER_ADMIN';
  ACT_CONFIG_ADMIN    = 'CONFIG_ADMIN';
  ACT_AUDIT_VIEW      = 'AUDIT_VIEW';
  ACT_REPORT_VIEW     = 'REPORT_VIEW';
  ACT_CUSTOMER_WRITE  = 'CUSTOMER_WRITE';
  ACT_POLICY_QUOTE    = 'POLICY_QUOTE';
  ACT_POLICY_BIND     = 'POLICY_BIND';
  ACT_REFERRAL_DECIDE = 'REFERRAL_DECIDE';
  ACT_POLICY_ENDORSE  = 'POLICY_ENDORSE';
  ACT_POLICY_RENEW    = 'POLICY_RENEW';
  ACT_POLICY_CANCEL   = 'POLICY_CANCEL';
  ACT_CLAIM_FILE      = 'CLAIM_FILE';
  ACT_CLAIM_RESERVE   = 'CLAIM_RESERVE';
  ACT_CLAIM_PAY       = 'CLAIM_PAY';
  ACT_CLAIM_APPROVE   = 'CLAIM_APPROVE';
  ACT_CLAIM_STATUS    = 'CLAIM_STATUS';
  ACT_CLAIM_RECOVER   = 'CLAIM_RECOVER';
  ACT_PLAN_CREATE     = 'PLAN_CREATE';
  ACT_PAYMENT_RECORD  = 'PAYMENT_RECORD';
  ACT_REFUND_ISSUE    = 'REFUND_ISSUE';
  ACT_COMMISSION_VIEW = 'COMMISSION_VIEW';
  ACT_DOCUMENT_WRITE  = 'DOCUMENT_WRITE';
  ACT_TASK_WRITE      = 'TASK_WRITE';
  ACT_BATCH_RUN       = 'BATCH_RUN';

  { Number of role/action pairs in the permission table below. }
  PERMISSION_COUNT = 64;

  { Policy statuses }
  POL_QUOTED    = 'QUOTED';
  POL_REFERRED  = 'REFERRED';
  POL_BOUND     = 'BOUND';
  POL_DECLINED  = 'DECLINED';
  POL_CANCELLED = 'CANCELLED';
  POL_EXPIRED   = 'EXPIRED';

  { Claim statuses }
  CLM_OPEN       = 'OPEN';
  CLM_FRAUD_HOLD = 'FRAUD_HOLD';
  CLM_SETTLED    = 'SETTLED';
  CLM_CLOSED     = 'CLOSED';
  CLM_DENIED     = 'DENIED';

  { Invoice statuses }
  INV_OPEN    = 'OPEN';
  INV_PAID    = 'PAID';
  INV_OVERDUE = 'OVERDUE';
  INV_VOID    = 'VOID';

  { Thresholds (config defaults; the application reads SYS_CONFIG in production) }
  MAX_FAILED_LOGINS    = 5;
  MIN_PASSWORD_LENGTH  = 10;
  CLAIM_APPROVAL_LIMIT = 500000;        { 5,000.00 in cents }
  REFERRAL_LIMIT       = 100000000;     { 1,000,000.00 in cents }
  MIN_COVERAGE_LIMIT   = 5000000;       { 50,000.00 in cents }
  MAX_COVERAGE_LIMIT   = 500000000;     { 5,000,000.00 in cents }
  BASE_RATE_PER_1000   = 320;           { 3.20 per 1,000 of limit, in cents }

type
  TPremiumInput = record
    CoverageLimit: TCents;
    Deductible: TCents;
    ConstructionClass: string;   { FRAME | MASONRY | FIRE_RESISTIVE }
    FloodZone: string;           { A | X }
    YearBuilt: Integer;
    CurrentYear: Integer;
  end;

  TPremiumResult = record
    Premium: TCents;
    Breakdown: string;
  end;

{ True when the role may perform the action. Unknown roles and unknown actions
  get nothing (this includes ADMIN: it holds the 25 listed actions, no more).
  The client uses this only to show or hide menu items; the database checks
  again with SP_AUTHZ, and that check is the one that counts. }
function CanPerform(const Role, Action: string): Boolean;

{ The permission table, for the parity test: index 0..PERMISSION_COUNT-1. }
procedure PermissionAt(Index: Integer; out Role, Action: string);

{ True for a legal policy status change, e.g. BOUND -> CANCELLED. }
function CanChangePolicyStatus(const FromStatus, ToStatus: string): Boolean;

{ True for a legal claim status change. Same moves as SP_CLAIM_STATUS:
  OPEN -> SETTLED | DENIED | FRAUD_HOLD, FRAUD_HOLD -> OPEN | DENIED,
  SETTLED -> CLOSED. CLOSED and DENIED are final. }
function CanChangeClaimStatus(const FromStatus, ToStatus: string): Boolean;

{ Rating: deterministic premium from limit, deductible, construction, flood
  zone and building age. Returns the premium and a text breakdown. Raises
  EArgumentException for out-of-range inputs. }
function RatePolicy(const Input: TPremiumInput): TPremiumResult;

{ Empty string when the risk can be bound automatically; otherwise the
  underwriting referral reason. }
function UnderwritingReferralReason(const Input: TPremiumInput): string;

{ Empty string when the claim payment is allowed; otherwise a message.
  CommittedSoFar is the sum of the claim's PAID and PENDING payments, the same
  total SP_CLAIM_PAY checks: a payment waiting for approval already uses up
  part of the claimed amount. }
function ValidateClaimPayment(Amount, ClaimedAmount, CommittedSoFar: TCents;
  const ClaimStatus: string): string;

{ True when a payment of this size needs a second approver. }
function ClaimPaymentNeedsApproval(Amount: TCents): Boolean;

{ Empty string when the reserve is allowed. }
function ValidateReserve(Reserve, ClaimedAmount, PaidSoFar: TCents): string;

{ Empty string when the invoice payment is allowed. }
function ValidateInvoicePayment(Amount, AmountDue, AmountPaidSoFar: TCents): string;

{ Status an invoice should show after a payment is applied. }
function InvoiceStatusAfterPayment(AmountDue, AmountPaidTotal: TCents;
  DueDate, Today: TDate; const CurrentStatus: string): string;

{ Empty string when the refund is allowed. }
function ValidateRefund(Amount, AmountPaidOnInvoice: TCents): string;

{ Empty string when the password meets the demo policy. }
function ValidatePasswordPolicy(const Password, Username: string): string;

{ True when the account should be locked after this many failed logins. }
function ShouldLockAccount(FailedLogins: Integer): Boolean;

{ RFC 4180 escaping for one CSV field. Quotes the field when it contains a
  comma, double quote, CR or LF, and doubles embedded quotes. }
function CsvField(const Value: string): string;

{ Formats a date as yyyy-mm-dd, independent of the locale. }
function IsoDate(Value: TDate): string;

{ Year-month-day difference helper for age-based rating (whole years). }
function WholeYearsBetween(FromYear, ToYear: Integer): Integer;

implementation

uses
  SysUtils;

const
  BP_ONE = 10000;

const
  { Role/action pairs, written in the same order as the INSERTs in
    database\08-reference.sql. }
  PermissionTable: array[0..PERMISSION_COUNT - 1] of string = (
    { ADMIN: 25 }
    'ADMIN/SESSION_USE', 'ADMIN/USER_ADMIN', 'ADMIN/CONFIG_ADMIN', 'ADMIN/AUDIT_VIEW',
    'ADMIN/REPORT_VIEW', 'ADMIN/CUSTOMER_WRITE', 'ADMIN/POLICY_QUOTE', 'ADMIN/POLICY_BIND',
    'ADMIN/REFERRAL_DECIDE', 'ADMIN/POLICY_ENDORSE', 'ADMIN/POLICY_RENEW', 'ADMIN/POLICY_CANCEL',
    'ADMIN/CLAIM_FILE', 'ADMIN/CLAIM_RESERVE', 'ADMIN/CLAIM_PAY', 'ADMIN/CLAIM_APPROVE',
    'ADMIN/CLAIM_STATUS', 'ADMIN/CLAIM_RECOVER', 'ADMIN/PLAN_CREATE', 'ADMIN/PAYMENT_RECORD',
    'ADMIN/REFUND_ISSUE', 'ADMIN/COMMISSION_VIEW', 'ADMIN/DOCUMENT_WRITE', 'ADMIN/TASK_WRITE',
    'ADMIN/BATCH_RUN',
    { UNDERWRITER: 11 }
    'UNDERWRITER/SESSION_USE', 'UNDERWRITER/REPORT_VIEW', 'UNDERWRITER/CUSTOMER_WRITE',
    'UNDERWRITER/POLICY_QUOTE', 'UNDERWRITER/POLICY_BIND', 'UNDERWRITER/REFERRAL_DECIDE',
    'UNDERWRITER/POLICY_ENDORSE', 'UNDERWRITER/POLICY_RENEW', 'UNDERWRITER/POLICY_CANCEL',
    'UNDERWRITER/DOCUMENT_WRITE', 'UNDERWRITER/TASK_WRITE',
    { CLAIMS: 11 }
    'CLAIMS/SESSION_USE', 'CLAIMS/REPORT_VIEW', 'CLAIMS/CUSTOMER_WRITE', 'CLAIMS/CLAIM_FILE',
    'CLAIMS/CLAIM_RESERVE', 'CLAIMS/CLAIM_PAY', 'CLAIMS/CLAIM_APPROVE', 'CLAIMS/CLAIM_STATUS',
    'CLAIMS/CLAIM_RECOVER', 'CLAIMS/DOCUMENT_WRITE', 'CLAIMS/TASK_WRITE',
    { BILLING: 8 }
    'BILLING/SESSION_USE', 'BILLING/REPORT_VIEW', 'BILLING/PLAN_CREATE', 'BILLING/PAYMENT_RECORD',
    'BILLING/REFUND_ISSUE', 'BILLING/COMMISSION_VIEW', 'BILLING/DOCUMENT_WRITE', 'BILLING/TASK_WRITE',
    { AGENT: 5 }
    'AGENT/SESSION_USE', 'AGENT/REPORT_VIEW', 'AGENT/CUSTOMER_WRITE', 'AGENT/POLICY_QUOTE',
    'AGENT/COMMISSION_VIEW',
    { VIEWER: 2 }
    'VIEWER/SESSION_USE', 'VIEWER/REPORT_VIEW',
    { BATCH: 2 }
    'BATCH/SESSION_USE', 'BATCH/BATCH_RUN'
  );

procedure PermissionAt(Index: Integer; out Role, Action: string);
var
  Entry: string;
  Slash: Integer;
begin
  Entry := PermissionTable[Index];
  Slash := Pos('/', Entry);
  Role := Copy(Entry, 1, Slash - 1);
  Action := Copy(Entry, Slash + 1, Length(Entry));
end;

function CanPerform(const Role, Action: string): Boolean;
var
  Wanted: string;
  I: Integer;
begin
  Result := False;
  if (Role = '') or (Action = '') then
    Exit;
  Wanted := Role + '/' + Action;
  for I := 0 to PERMISSION_COUNT - 1 do
    if PermissionTable[I] = Wanted then
    begin
      Result := True;
      Exit;
    end;
end;

function CanChangeClaimStatus(const FromStatus, ToStatus: string): Boolean;
begin
  Result := False;
  if FromStatus = CLM_OPEN then
    Result := (ToStatus = CLM_SETTLED) or (ToStatus = CLM_DENIED) or
      (ToStatus = CLM_FRAUD_HOLD)
  else if FromStatus = CLM_FRAUD_HOLD then
    Result := (ToStatus = CLM_OPEN) or (ToStatus = CLM_DENIED)
  else if FromStatus = CLM_SETTLED then
    Result := ToStatus = CLM_CLOSED;
end;

function CanChangePolicyStatus(const FromStatus, ToStatus: string): Boolean;
begin
  Result := False;
  if FromStatus = POL_QUOTED then
    Result := (ToStatus = POL_REFERRED) or (ToStatus = POL_BOUND) or
      (ToStatus = POL_DECLINED)
  else if FromStatus = POL_REFERRED then
    Result := (ToStatus = POL_BOUND) or (ToStatus = POL_DECLINED)
  else if FromStatus = POL_BOUND then
    Result := (ToStatus = POL_CANCELLED) or (ToStatus = POL_EXPIRED)
  else if FromStatus = POL_CANCELLED then
    Result := ToStatus = POL_BOUND;   { reinstatement }
end;

function ConstructionBasisPoints(const ConstructionClass: string): Integer;
begin
  if ConstructionClass = 'FRAME' then
    Result := 12500
  else if ConstructionClass = 'MASONRY' then
    Result := BP_ONE
  else if ConstructionClass = 'FIRE_RESISTIVE' then
    Result := 8500
  else
    raise EArgumentException.Create('Unknown construction class: ' + ConstructionClass);
end;

function DeductibleBasisPoints(Deductible: TCents): Integer;
begin
  if Deductible = 50000 then
    Result := BP_ONE
  else if Deductible = 100000 then
    Result := 9500
  else if Deductible = 250000 then
    Result := 8800
  else if Deductible = 500000 then
    Result := 8000
  else
    raise EArgumentException.Create('Deductible must be 500, 1000, 2500 or 5000 dollars');
end;

function WholeYearsBetween(FromYear, ToYear: Integer): Integer;
begin
  Result := ToYear - FromYear;
  if Result < 0 then
    Result := 0;
end;

function RatePolicy(const Input: TPremiumInput): TPremiumResult;
var
  Premium: TCents;
  Construction, Deduct, Flood, Age: Integer;
  AgeYears: Integer;
  Notes: string;
begin
  if (Input.CoverageLimit < MIN_COVERAGE_LIMIT) or (Input.CoverageLimit > MAX_COVERAGE_LIMIT) then
    raise EArgumentException.Create('Coverage limit must be between 50,000.00 and 5,000,000.00');
  if (Input.FloodZone <> 'A') and (Input.FloodZone <> 'X') then
    raise EArgumentException.Create('Flood zone must be A or X');
  if (Input.YearBuilt < 1800) or (Input.YearBuilt > Input.CurrentYear) then
    raise EArgumentException.Create('Year built is out of range');

  Construction := ConstructionBasisPoints(Input.ConstructionClass);
  Deduct := DeductibleBasisPoints(Input.Deductible);
  if Input.FloodZone = 'A' then
    Flood := 14000
  else
    Flood := BP_ONE;
  AgeYears := WholeYearsBetween(Input.YearBuilt, Input.CurrentYear);
  if AgeYears > 50 then
    Age := 11000
  else
    Age := BP_ONE;

  { Integer steps, rounded half-up at each step, so no float error. }
  Premium := MulDivRound(Input.CoverageLimit, BASE_RATE_PER_1000, 100000);
  Notes := 'base=' + CentsToText(Premium);
  Premium := MulDivRound(Premium, Construction, BP_ONE);
  Notes := Notes + ' construction=' + IntToStr(Construction);
  Premium := MulDivRound(Premium, Flood, BP_ONE);
  Notes := Notes + ' flood=' + IntToStr(Flood);
  Premium := MulDivRound(Premium, Age, BP_ONE);
  Notes := Notes + ' age=' + IntToStr(Age);
  Premium := MulDivRound(Premium, Deduct, BP_ONE);
  Notes := Notes + ' deductible=' + IntToStr(Deduct);

  Result.Premium := Premium;
  Result.Breakdown := Notes;
end;

function UnderwritingReferralReason(const Input: TPremiumInput): string;
begin
  Result := '';
  if Input.CoverageLimit > REFERRAL_LIMIT then
    Result := 'Coverage above 1,000,000.00 needs underwriter review'
  else if (Input.ConstructionClass = 'FRAME') and (Input.YearBuilt < 1960) then
    Result := 'Frame construction built before 1960'
  else if (Input.FloodZone = 'A') and (Input.CoverageLimit > 50000000) then
    Result := 'Flood zone A above 500,000.00';
end;

function ValidateClaimPayment(Amount, ClaimedAmount, CommittedSoFar: TCents;
  const ClaimStatus: string): string;
begin
  Result := '';
  if Amount <= 0 then
    Result := 'Payment must be greater than zero'
  else if (ClaimStatus <> CLM_OPEN) and (ClaimStatus <> CLM_SETTLED) then
    Result := 'Claim is ' + ClaimStatus + '; payments need an OPEN or SETTLED claim'
  else if CommittedSoFar + Amount > ClaimedAmount then
    Result := 'Payment would exceed the claimed amount (' + CentsToText(ClaimedAmount - CommittedSoFar) + ' left)';
end;

function ClaimPaymentNeedsApproval(Amount: TCents): Boolean;
begin
  Result := Amount > CLAIM_APPROVAL_LIMIT;
end;

function ValidateReserve(Reserve, ClaimedAmount, PaidSoFar: TCents): string;
begin
  Result := '';
  if Reserve < 0 then
    Result := 'Reserve cannot be negative'
  else if Reserve > ClaimedAmount - PaidSoFar then
    Result := 'Reserve cannot exceed the unpaid claimed amount';
end;

function ValidateInvoicePayment(Amount, AmountDue, AmountPaidSoFar: TCents): string;
begin
  Result := '';
  if Amount <= 0 then
    Result := 'Payment must be greater than zero'
  else if AmountPaidSoFar + Amount > AmountDue then
    Result := 'Payment is more than the balance (' + CentsToText(AmountDue - AmountPaidSoFar) + ' due)';
end;

function InvoiceStatusAfterPayment(AmountDue, AmountPaidTotal: TCents;
  DueDate, Today: TDate; const CurrentStatus: string): string;
begin
  if CurrentStatus = INV_VOID then
    Result := INV_VOID
  else if AmountPaidTotal >= AmountDue then
    Result := INV_PAID
  else if DueDate < Today then
    Result := INV_OVERDUE
  else
    Result := INV_OPEN;
end;

function ValidateRefund(Amount, AmountPaidOnInvoice: TCents): string;
begin
  Result := '';
  if Amount <= 0 then
    Result := 'Refund must be greater than zero'
  else if Amount > AmountPaidOnInvoice then
    Result := 'Refund is more than the amount paid on this invoice';
end;

function ValidatePasswordPolicy(const Password, Username: string): string;
var
  I: Integer;
  HasLetter, HasDigit: Boolean;
begin
  Result := '';
  HasLetter := False;
  HasDigit := False;
  if Length(Password) < MIN_PASSWORD_LENGTH then
    Result := 'Password must be at least 10 characters'
  else
  begin
    for I := 1 to Length(Password) do
    begin
      if Password[I] in ['a'..'z', 'A'..'Z'] then
        HasLetter := True
      else if Password[I] in ['0'..'9'] then
        HasDigit := True;
    end;
    if not (HasLetter and HasDigit) then
      Result := 'Password must contain a letter and a digit'
    else if (Username <> '') and (Pos(LowerCase(Username), LowerCase(Password)) > 0) then
      Result := 'Password must not contain the username';
  end;
end;

function ShouldLockAccount(FailedLogins: Integer): Boolean;
begin
  Result := FailedLogins >= MAX_FAILED_LOGINS;
end;

function CsvField(const Value: string): string;
var
  I: Integer;
  NeedsQuotes: Boolean;
begin
  NeedsQuotes := False;
  for I := 1 to Length(Value) do
    if Value[I] in [',', '"', #13, #10] then
    begin
      NeedsQuotes := True;
      Break;
    end;
  if not NeedsQuotes then
    Result := Value
  else
    Result := '"' + StringReplace(Value, '"', '""', [rfReplaceAll]) + '"';
end;

function IsoDate(Value: TDate): string;
begin
  Result := FormatDateTime('yyyy-mm-dd', Value);
end;

end.
