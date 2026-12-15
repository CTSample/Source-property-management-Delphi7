program TestCryptoMoney;

{ Console tests for the pure units: Northstar.Crypto and Northstar.Money.
  Expected values are published vectors (FIPS 180-1, RFC 2202, RFC 6070),
  not values computed by this code. }

{$IFDEF FPC}{$MODE DELPHI}{$H+}{$ENDIF}
{$APPTYPE CONSOLE}

uses
  SysUtils,
{$IFDEF FPC}
  NsTestKit, NsCrypto, NsMoney;
{$ELSE}
  NsTestKit in 'NsTestKit.pas',
  NsCrypto in '..\src\NsCrypto.pas',
  NsMoney in '..\src\NsMoney.pas';
{$ENDIF}

procedure NegativeMulDivRaises;
begin
  MulDivRound(-1, 1, 1);
end;

procedure ZeroDenominatorRaises;
begin
  MulDivRound(1, 1, 0);
end;

procedure OddHexRaises;
begin
  HexToBytes('abc');
end;

procedure BadHexDigitRaises;
begin
  HexToBytes('zz');
end;

procedure TestSha1;
begin
  BeginSuite('SHA-1 (FIPS 180-1 vectors)');
  CheckEquals('da39a3ee5e6b4b0d3255bfef95601890afd80709',
    BytesToHex(Sha1Raw('')), 'empty message');
  CheckEquals('a9993e364706816aba3e25717850c26c9cd0d89d',
    BytesToHex(Sha1Raw('abc')), 'abc');
  CheckEquals('84983e441c3bd26ebaae4aa1f95129e5e54670f1',
    BytesToHex(Sha1Raw('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq')),
    'two-block message');
end;

procedure TestHmac;
begin
  BeginSuite('HMAC-SHA1 (RFC 2202)');
  CheckEquals('b617318655057264e28bc0b6fb378c8ef146be00',
    BytesToHex(HmacSha1(StringOfChar(Chr($0B), 20), 'Hi There')), 'case 1');
  CheckEquals('effcdf6ae5eb2fa2d27416d5f184df9c259a7c79',
    BytesToHex(HmacSha1('Jefe', 'what do ya want for nothing?')), 'case 2');
  CheckEquals('aa4ae5e15272d00e95705637ce8a3b55ed402112',
    BytesToHex(HmacSha1(StringOfChar(Chr($AA), 80),
      'Test Using Larger Than Block-Size Key - Hash Key First')), 'case 6 long key');
end;

procedure TestPbkdf2;
begin
  BeginSuite('PBKDF2-HMAC-SHA1 (RFC 6070)');
  CheckEquals('0c60c80f961f0e71f3a9b524af6012062fe037a6',
    BytesToHex(Pbkdf2HmacSha1('password', 'salt', 1, 20)), 'c=1');
  CheckEquals('ea6c014dc72d6f8ccd1ed92ace1d41f0d8de8957',
    BytesToHex(Pbkdf2HmacSha1('password', 'salt', 2, 20)), 'c=2');
  CheckEquals('4b007901b765489abead49d926f721d065a429c1',
    BytesToHex(Pbkdf2HmacSha1('password', 'salt', 4096, 20)), 'c=4096');
  CheckEquals('3d2eec4fe41c849b80c8d83662c0e44a8b291a964cf2f07038',
    BytesToHex(Pbkdf2HmacSha1('passwordPASSWORDpassword',
      'saltSALTsaltSALTsaltSALTsaltSALTsalt', 4096, 25)), 'c=4096 long, 25 bytes');
end;

procedure TestStoredHash;
var
  H1, H2: string;
begin
  BeginSuite('Stored password hash');
  DeriveStoredHash('Demo#Pass1', '00112233445566778899aabbccddeeff', 1000, H1);
  DeriveStoredHash('Demo#Pass1', '00112233445566778899aabbccddeeff', 1000, H2);
  CheckEquals(H1, H2, 'same salt and password are deterministic');
  Check(VerifyPassword('Demo#Pass1', '00112233445566778899aabbccddeeff', H1, 1000),
    'correct password verifies');
  Check(not VerifyPassword('demo#pass1', '00112233445566778899aabbccddeeff', H1, 1000),
    'wrong case is rejected');
  Check(not VerifyPassword('Demo#Pass1', 'ffeeddccbbaa99887766554433221100', H1, 1000),
    'different salt is rejected');
  Check(not VerifyPassword('Demo#Pass1', '00112233445566778899aabbccddeeff', H1, 1001),
    'different iteration count is rejected');
  Check(FixedTimeEquals('abc', 'abc'), 'fixed-time equal');
  Check(not FixedTimeEquals('abc', 'abd'), 'fixed-time differs');
  Check(not FixedTimeEquals('abc', 'ab'), 'fixed-time length differs');
  CheckRaises('odd-length hex', OddHexRaises);
  CheckRaises('bad hex digit', BadHexDigitRaises);
  CheckEquals('00ff10', BytesToHex(HexToBytes('00FF10')), 'hex round trip lower-cases');
end;

procedure TestMoneyText;
var
  C: TCents;
begin
  BeginSuite('Money text');
  CheckEquals('0.00', CentsToText(0), 'zero');
  CheckEquals('0.05', CentsToText(5), 'five cents');
  CheckEquals('12.30', CentsToText(1230), 'trailing zero');
  CheckEquals('-12.34', CentsToText(-1234), 'negative');
  CheckEquals('1234567.89', CentsToText(123456789), 'large');
  Check(TryParseMoney('1234', C) and (C = 123400), 'whole number');
  Check(TryParseMoney('1,234.56', C) and (C = 123456), 'thousands separator');
  Check(TryParseMoney('0.5', C) and (C = 50), 'one decimal digit');
  Check(TryParseMoney('-12.00', C) and (C = -1200), 'negative amount');
  Check(TryParseMoney('.75', C) and (C = 75), 'leading dot');
  Check(not TryParseMoney('', C), 'empty rejected');
  Check(not TryParseMoney('abc', C), 'letters rejected');
  Check(not TryParseMoney('1e3', C), 'exponent rejected');
  Check(not TryParseMoney('1.234', C), 'three decimals rejected');
  Check(not TryParseMoney('1.2.3', C), 'two dots rejected');
  Check(not TryParseMoney('1234567890123', C), 'more than 12 integer digits rejected');
  Check(not TryParseMoney('-', C), 'lone minus rejected');
end;

procedure TestMulDiv;
begin
  BeginSuite('MulDivRound');
  CheckEquals(150, MulDivRound(1000, 3, 20), '15 percent of 1000');
  CheckEquals(1, MulDivRound(1, 1, 2), 'half rounds up');
  CheckEquals(0, MulDivRound(1, 1, 3), 'a third rounds down');
  CheckEquals(667, MulDivRound(1000, 2, 3), 'two thirds');
  CheckEquals(0, MulDivRound(0, 5, 7), 'zero value');
  CheckRaises('negative operand', NegativeMulDivRaises);
  CheckRaises('zero denominator', ZeroDenominatorRaises);
end;

begin
  TestSha1;
  TestHmac;
  TestPbkdf2;
  TestStoredHash;
  TestMoneyText;
  TestMulDiv;
  Halt(TestExitCode);
end.
