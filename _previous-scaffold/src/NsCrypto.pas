unit NsCrypto;

{ Password hashing for the demo system, written in plain Pascal because
  Delphi 7 has no built-in PBKDF2 or SHA-2. Implements:
    - SHA-1 (FIPS 180-1)
    - HMAC-SHA1 (RFC 2104)
    - PBKDF2-HMAC-SHA1 (RFC 2898 / RFC 6070)
  SHA-1 and PBKDF2-HMAC-SHA1 are period-appropriate for a 2000-2005 profile.
  They are a documented limitation for any production use.

  Strings are byte strings (AnsiString in Delphi 7); each Char is one byte. }

{$IFDEF FPC}{$MODE DELPHI}{$H+}{$ENDIF}
{$Q-}{$R-}

interface

{ Raw 20-byte SHA-1 digest of a byte string. }
function Sha1Raw(const Message: AnsiString): AnsiString;

{ Raw 20-byte HMAC-SHA1. }
function HmacSha1(const Key, Message: AnsiString): AnsiString;

{ PBKDF2-HMAC-SHA1 producing DkLen raw bytes. }
function Pbkdf2HmacSha1(const Password, Salt: AnsiString;
  Iterations, DkLen: Integer): AnsiString;

{ Lower-case hexadecimal text for a byte string. }
function BytesToHex(const Data: AnsiString): string;

{ Decodes hexadecimal text; raises an exception on odd length or bad digits. }
function HexToBytes(const Hex: string): AnsiString;

{ Constant-time comparison of two byte strings. }
function FixedTimeEquals(const A, B: AnsiString): Boolean;

{ Derives the stored hash for a password. Returns the salt and hash in hex. }
procedure DeriveStoredHash(const Password: string; const SaltHex: string;
  Iterations: Integer; out HashHex: string);

{ True when Password matches the stored salt, hash and iteration count. }
function VerifyPassword(const Password, SaltHex, HashHex: string;
  Iterations: Integer): Boolean;

implementation

uses
  SysUtils;

function RotL(X: Cardinal; N: Integer): Cardinal;
begin
  Result := (X shl N) or (X shr (32 - N));
end;

function Sha1Raw(const Message: AnsiString): AnsiString;
var
  H0, H1, H2, H3, H4: Cardinal;
  A, B, C, D, E, F, K, Temp: Cardinal;
  W: array[0..79] of Cardinal;
  Buf: AnsiString;
  BitLen: Int64;
  I, BlockStart: Integer;

  function ReadWord32(const S: AnsiString; Index: Integer): Cardinal;
  begin
    Result := (Cardinal(Ord(S[Index])) shl 24) or
      (Cardinal(Ord(S[Index + 1])) shl 16) or
      (Cardinal(Ord(S[Index + 2])) shl 8) or
      Cardinal(Ord(S[Index + 3]));
  end;

  function Hex32(Value: Cardinal): AnsiString;
  begin
    Result := Chr(Byte((Value shr 24) and $FF)) + Chr(Byte((Value shr 16) and $FF)) +
      Chr(Byte((Value shr 8) and $FF)) + Chr(Byte(Value and $FF));
  end;

begin
  H0 := $67452301;
  H1 := $EFCDAB89;
  H2 := $98BADCFE;
  H3 := $10325476;
  H4 := $C3D2E1F0;

  BitLen := Int64(Length(Message)) * 8;
  Buf := Message + Chr($80);
  while (Length(Buf) mod 64) <> 56 do
    Buf := Buf + Chr(0);
  for I := 7 downto 0 do
    Buf := Buf + Chr(Byte((BitLen shr (I * 8)) and $FF));

  BlockStart := 1;
  while BlockStart <= Length(Buf) do
  begin
    for I := 0 to 15 do
      W[I] := ReadWord32(Buf, BlockStart + I * 4);
    for I := 16 to 79 do
      W[I] := RotL(W[I - 3] xor W[I - 8] xor W[I - 14] xor W[I - 16], 1);

    A := H0;
    B := H1;
    C := H2;
    D := H3;
    E := H4;
    for I := 0 to 79 do
    begin
      if I < 20 then
      begin
        F := (B and C) or ((not B) and D);
        K := $5A827999;
      end
      else if I < 40 then
      begin
        F := B xor C xor D;
        K := $6ED9EBA1;
      end
      else if I < 60 then
      begin
        F := (B and C) or (B and D) or (C and D);
        K := $8F1BBCDC;
      end
      else
      begin
        F := B xor C xor D;
        K := $CA62C1D6;
      end;
      Temp := RotL(A, 5) + F + E + K + W[I];
      E := D;
      D := C;
      C := RotL(B, 30);
      B := A;
      A := Temp;
    end;
    H0 := H0 + A;
    H1 := H1 + B;
    H2 := H2 + C;
    H3 := H3 + D;
    H4 := H4 + E;
    Inc(BlockStart, 64);
  end;

  Result := Hex32(H0) + Hex32(H1) + Hex32(H2) + Hex32(H3) + Hex32(H4);
end;

function HmacSha1(const Key, Message: AnsiString): AnsiString;
var
  K, IPad, OPad: AnsiString;
  I: Integer;
begin
  K := Key;
  if Length(K) > 64 then
    K := Sha1Raw(K);
  while Length(K) < 64 do
    K := K + Chr(0);
  IPad := '';
  OPad := '';
  for I := 1 to 64 do
  begin
    IPad := IPad + Chr(Ord(K[I]) xor $36);
    OPad := OPad + Chr(Ord(K[I]) xor $5C);
  end;
  Result := Sha1Raw(OPad + Sha1Raw(IPad + Message));
end;

function Pbkdf2HmacSha1(const Password, Salt: AnsiString;
  Iterations, DkLen: Integer): AnsiString;
var
  U, T, BlockIndex: AnsiString;
  Block, Round, J: Integer;
begin
  if (Iterations < 1) or (DkLen < 1) then
    raise Exception.Create('PBKDF2: iterations and key length must be positive');
  Result := '';
  Block := 1;
  while Length(Result) < DkLen do
  begin
    BlockIndex := Chr((Block shr 24) and $FF) + Chr((Block shr 16) and $FF) +
      Chr((Block shr 8) and $FF) + Chr(Block and $FF);
    U := HmacSha1(Password, Salt + BlockIndex);
    T := U;
    for Round := 2 to Iterations do
    begin
      U := HmacSha1(Password, U);
      for J := 1 to Length(T) do
        T[J] := Chr(Ord(T[J]) xor Ord(U[J]));
    end;
    Result := Result + T;
    Inc(Block);
  end;
  Result := Copy(Result, 1, DkLen);
end;

function BytesToHex(const Data: AnsiString): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(Data) do
    Result := Result + LowerCase(IntToHex(Ord(Data[I]), 2));
end;

function HexDigitValue(C: Char): Integer;
begin
  if C in ['0'..'9'] then
    Result := Ord(C) - Ord('0')
  else if C in ['a'..'f'] then
    Result := Ord(C) - Ord('a') + 10
  else if C in ['A'..'F'] then
    Result := Ord(C) - Ord('A') + 10
  else
    raise Exception.Create('Invalid hexadecimal digit');
end;

function HexToBytes(const Hex: string): AnsiString;
var
  I: Integer;
begin
  if (Length(Hex) mod 2) <> 0 then
    raise Exception.Create('Hexadecimal text must have an even length');
  Result := '';
  I := 1;
  while I < Length(Hex) do
  begin
    Result := Result + Chr(Byte(HexDigitValue(Hex[I]) * 16 + HexDigitValue(Hex[I + 1])));
    Inc(I, 2);
  end;
end;

function FixedTimeEquals(const A, B: AnsiString): Boolean;
var
  I: Integer;
  Diff: Integer;
begin
  Diff := Length(A) xor Length(B);
  for I := 1 to Length(A) do
    if I <= Length(B) then
      Diff := Diff or (Ord(A[I]) xor Ord(B[I]));
  Result := Diff = 0;
end;

procedure DeriveStoredHash(const Password: string; const SaltHex: string;
  Iterations: Integer; out HashHex: string);
begin
  HashHex := BytesToHex(Pbkdf2HmacSha1(AnsiString(Password),
    HexToBytes(SaltHex), Iterations, 20));
end;

function VerifyPassword(const Password, SaltHex, HashHex: string;
  Iterations: Integer): Boolean;
var
  Computed: string;
begin
  DeriveStoredHash(Password, SaltHex, Iterations, Computed);
  Result := FixedTimeEquals(AnsiString(Computed), AnsiString(LowerCase(HashHex)));
end;

end.
