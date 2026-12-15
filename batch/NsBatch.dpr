program NsBatch;

{$IFDEF FPC}{$MODE DELPHI}{$ENDIF}
{$APPTYPE CONSOLE}

uses
  SysUtils,
  NsDb in '..\src\NsDb.pas',
  NsCrypto in '..\src\NsCrypto.pas';

procedure Usage;
begin
  WriteLn('Usage: NsBatch.exe JobName DatabaseName BatchPassword');
  WriteLn('Jobs: RENEWAL EXPIRATION OVERDUE FRAUD_SCAN RESERVE_REVIEW');
end;

var
  DB: TNsDatabase;
  Job, DatabaseName, Password: string;
  BatchId: Integer;
  Failure: string;
begin
  if ParamCount <> 3 then
  begin
    Usage;
    Halt(2);
  end;
  Job := UpperCase(ParamStr(1));
  DatabaseName := ParamStr(2);
  Password := ParamStr(3);
  DB := TNsDatabase.Create;
  try
    DB.Configure(DatabaseName, 'SYSDBA', '', 'WIN1252');
    DB.Connect;
    if not DB.Login('batch1', Password) then Halt(3);
    BatchId := DB.StartBatch(Job);
    if BatchId = 0 then Halt(4);
    DB.CallMutating('SP_BATCH_' + Job, 'BATCH_RUN',
      ['P_TOKEN', 'P_BATCH_ID'], [DB.Session.Token, BatchId]);
  except
    on E: Exception do
    begin
      Failure := E.Message;
      if (BatchId > 0) and DB.IsConnected then
      begin
        try
          DB.CallMutating('SP_BATCH_FAIL', 'BATCH_RUN',
            ['P_TOKEN', 'P_BATCH_ID', 'P_MESSAGE'],
            [DB.Session.Token, BatchId, Copy(Failure, 1, 255)]);
        except
        end;
      end;
      WriteLn('Batch failed: ' + Failure);
      Halt(1);
    end;
  end;
  DB.Disconnect;
  DB.Free;
end.
