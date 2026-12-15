unit NsMoney;

{ Money as integer minor units (cents). No floating-point arithmetic is used
  for any amount. Pure unit: no VCL, no database. }

{$IFDEF FPC}{$MODE DELPHI}{$H+}{$ENDIF}

interface

type
  TCents = Int64;

{ Formats cents as "1234.56" (sign kept, always two decimals). }
function CentsToText(Cents: TCents): string;

{ Parses "1234", "1234.5", "1,234.56" or "-12.00". Rejects more than two
  decimals, exponents, letters and empty text. }
function TryParseMoney(const Text: string; out Cents: TCents): Boolean;

{ Computes Value * Numerator / Denominator, rounded half up. Value and the
  result must be non-negative; Denominator must be positive. }
function MulDivRound(Value, Numerator, Denominator: TCents): TCents;

implementation

uses
  SysUtils;

function CentsToText(Cents: TCents): string;
var
  Magnitude, Whole, Frac: TCents;
  Sign: string;
begin
  if Cents < 0 then
  begin
    Sign := '-';
    Magnitude := -Cents;
  end
  else
  begin
    Sign := '';
    Magnitude := Cents;
  end;
  Whole := Magnitude div 100;
  Frac := Magnitude mod 100;
  if Frac < 10 then
    Result := Sign + IntToStr(Whole) + '.0' + IntToStr(Frac)
  else
    Result := Sign + IntToStr(Whole) + '.' + IntToStr(Frac);
end;

function TryParseMoney(const Text: string; out Cents: TCents): Boolean;
var
  S, IntPart, FracPart: string;
  P, I: Integer;
  Negative: Boolean;
  Value: TCents;
begin
  Result := False;
  Cents := 0;
  S := Trim(Text);
  S := StringReplace(S, ',', '', [rfReplaceAll]);
  Negative := False;
  if (S <> '') and (S[1] = '-') then
  begin
    Negative := True;
    Delete(S, 1, 1);
  end;
  P := Pos('.', S);
  if P = 0 then
  begin
    IntPart := S;
    FracPart := '';
  end
  else
  begin
    IntPart := Copy(S, 1, P - 1);
    FracPart := Copy(S, P + 1, Length(S));
  end;
  if (IntPart = '') and (FracPart = '') then
    Exit;
  if (Length(IntPart) > 12) or (Length(FracPart) > 2) then
    Exit;
  for I := 1 to Length(IntPart) do
    if not (IntPart[I] in ['0'..'9']) then
      Exit;
  for I := 1 to Length(FracPart) do
    if not (FracPart[I] in ['0'..'9']) then
      Exit;
  if FracPart = '' then
    FracPart := '00'
  else if Length(FracPart) = 1 then
    FracPart := FracPart + '0';
  Value := StrToInt64Def(IntPart, 0) * 100 + StrToInt64(FracPart);
  if Negative then
    Value := -Value;
  Cents := Value;
  Result := True;
end;

function MulDivRound(Value, Numerator, Denominator: TCents): TCents;
begin
  if Denominator <= 0 then
    raise Exception.Create('MulDivRound: denominator must be positive');
  if (Value < 0) or (Numerator < 0) then
    raise Exception.Create('MulDivRound: operands must be non-negative');
  Result := (Value * Numerator + Denominator div 2) div Denominator;
end;

end.
