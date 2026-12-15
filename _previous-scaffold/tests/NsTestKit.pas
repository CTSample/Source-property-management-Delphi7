unit NsTestKit;

{ Minimal assertion helpers for console test programs. Each test program
  calls Check/CheckEquals and ends with TestExitCode, so a failure gives a
  non-zero process exit code that scripts can test. }

{$IFDEF FPC}{$MODE DELPHI}{$H+}{$ENDIF}

interface

type
  TTestProc = procedure;

procedure BeginSuite(const Name: string);
procedure Check(Condition: Boolean; const What: string);
procedure CheckEquals(const Expected, Actual, What: string); overload;
procedure CheckEquals(Expected, Actual: Int64; const What: string); overload;
procedure CheckRaises(const What: string; Proc: TTestProc);
function TestExitCode: Integer;

implementation

uses
  SysUtils;

var
  Passed: Integer = 0;
  Failed: Integer = 0;

procedure BeginSuite(const Name: string);
begin
  WriteLn('== ', Name);
end;

procedure Check(Condition: Boolean; const What: string);
begin
  if Condition then
    Inc(Passed)
  else
  begin
    Inc(Failed);
    WriteLn('FAIL: ', What);
  end;
end;

procedure CheckEquals(const Expected, Actual, What: string);
begin
  if Expected = Actual then
    Inc(Passed)
  else
  begin
    Inc(Failed);
    WriteLn('FAIL: ', What, ' expected [', Expected, '] actual [', Actual, ']');
  end;
end;

procedure CheckEquals(Expected, Actual: Int64; const What: string);
begin
  if Expected = Actual then
    Inc(Passed)
  else
  begin
    Inc(Failed);
    WriteLn('FAIL: ', What, ' expected [', IntToStr(Expected), '] actual [',
      IntToStr(Actual), ']');
  end;
end;

procedure CheckRaises(const What: string; Proc: TTestProc);
var
  Raised: Boolean;
begin
  Raised := False;
  try
    Proc;
  except
    Raised := True;
  end;
  Check(Raised, What + ' (expected an exception)');
end;

function TestExitCode: Integer;
begin
  WriteLn('passed=', Passed, ' failed=', Failed);
  if Failed = 0 then
    Result := 0
  else
    Result := 1;
end;

end.
