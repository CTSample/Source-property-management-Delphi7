unit NsDb;

{ Era-appropriate IBX database boundary for the Northstar application.
  All writes are stored-procedure calls; NsDb never contains insurance rules.
  IBX manages direct TIBDatabase/TIBTransaction access to Firebird. }

{$IFDEF FPC}{$MODE DELPHI}{$H+}{$ENDIF}

interface

uses
  Classes, SysUtils, IBDatabase, IBQuery, IBTable;

type
  TNsSession = record
    Token: string;
    UserId: Integer;
    UserName: string;
    FullName: string;
    RoleCode: string;
  end;

  TNsDatabase = class
  private
    FDatabase: TIBDatabase;
    FTransaction: TIBTransaction;
    FQuery: TIBQuery;
    FSession: TNsSession;
    function NewQuery: TIBQuery;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Configure(const DatabaseName, UserName, Password, Charset: string);
    procedure Connect;
    procedure Disconnect;
    function IsConnected: Boolean;
    procedure Commit;
    procedure Rollback;
    function Login(const UserName, Password: string): Boolean;
    procedure Logout;
    function CallMutating(const ProcName, ActionName: string;
      const ParamNames: array of string;
      const Params: array of Variant): Boolean;
    function StartBatch(const JobName: string): Integer;
    procedure FillGrid(const SQLText: string; const DataSet: TIBQuery);
    procedure FillProcedure(const ProcName: string;
      const DataSet: TIBQuery;
      const ParamNames: array of string;
      const Params: array of Variant);
    property Session: TNsSession read FSession;
  end;

implementation

uses
  IB, NsCrypto;

constructor TNsDatabase.Create;
begin
  inherited Create;
  FDatabase := nil;
  FTransaction := nil;
  FQuery := nil;
  FillChar(FSession, SizeOf(FSession), 0);
end;

destructor TNsDatabase.Destroy;
begin
  if FSession.Token <> '' then
  begin
    try Logout; except end;
  end;
  if FQuery <> nil then FQuery.Free;
  if FTransaction <> nil then FTransaction.Free;
  if FDatabase <> nil then FDatabase.Free;
  inherited Destroy;
end;

procedure TNsDatabase.Configure(const DatabaseName, UserName, Password, Charset: string);
begin
  if FDatabase <> nil then FDatabase.Free;
  if FTransaction <> nil then FTransaction.Free;
  FDatabase := TIBDatabase.Create(nil);
  FDatabase.DatabaseName := DatabaseName;
  FDatabase.Params.Clear;
  FDatabase.Params.Add('user_name=' + UserName);
  FDatabase.Params.Add('password=' + Password);
  FDatabase.Params.Add('lc_ctype=' + Charset);
  FDatabase.LoginPrompt := False;
  FTransaction := TIBTransaction.Create(nil);
  FTransaction.DefaultDatabase := FDatabase;
  FDatabase.DefaultTransaction := FTransaction;
end;

procedure TNsDatabase.Connect;
begin
  if FDatabase = nil then
    raise Exception.Create('Configure the database before connecting');
  FDatabase.Connected := True;
  FTransaction.StartTransaction;
end;

procedure TNsDatabase.Disconnect;
begin
  if FSession.Token <> '' then Logout;
  if (FTransaction <> nil) and FTransaction.InTransaction then
    FTransaction.Rollback;
  if (FDatabase <> nil) and FDatabase.Connected then
    FDatabase.Connected := False;
end;

function TNsDatabase.IsConnected: Boolean;
begin
  Result := (FDatabase <> nil) and FDatabase.Connected;
end;

procedure TNsDatabase.Commit;
begin
  if FTransaction.InTransaction then FTransaction.Commit;
  FTransaction.StartTransaction;
end;

procedure TNsDatabase.Rollback;
begin
  if FTransaction.InTransaction then FTransaction.Rollback;
  FTransaction.StartTransaction;
end;

function TNsDatabase.NewQuery: TIBQuery;
begin
  Result := TIBQuery.Create(nil);
  Result.Database := FDatabase;
  Result.Transaction := FTransaction;
end;

function TNsDatabase.Login(const UserName, Password: string): Boolean;
var
  ParamsQuery: TIBQuery;
  SaltHex, HashHex: string;
  Iterations: Integer;
  LoginQuery: TIBQuery;
  Token: string;
  I: Integer;
begin
  Result := False;
  Token := '';
  for I := 1 to 32 do
    Token := Token + LowerCase(IntToHex(Random($100), 2));
  if Length(Token) > 32 then SetLength(Token, 32);

  ParamsQuery := NewQuery;
  try
    ParamsQuery.SQL.Text :=
      'SELECT SALT_HEX, ITERATIONS FROM SP_LOGIN_PARAMS(:P_USERNAME)';
    ParamsQuery.ParamByName('P_USERNAME').AsString := UserName;
    ParamsQuery.Open;
    SaltHex := ParamsQuery.FieldByName('SALT_HEX').AsString;
    Iterations := ParamsQuery.FieldByName('ITERATIONS').AsInteger;
  finally
    ParamsQuery.Free;
  end;
  DeriveStoredHash(Password, SaltHex, Iterations, HashHex);

  LoginQuery := NewQuery;
  try
    LoginQuery.SQL.Text := 'EXECUTE PROCEDURE SP_LOGIN(:P_USERNAME, :P_HASH_HEX, :P_TOKEN)';
    LoginQuery.ParamByName('P_USERNAME').AsString := UserName;
    LoginQuery.ParamByName('P_HASH_HEX').AsString := HashHex;
    LoginQuery.ParamByName('P_TOKEN').AsString := Token;
    LoginQuery.Open;
    if LoginQuery.FieldByName('OK_FLAG').AsInteger = 1 then
    begin
      FSession.Token := Token;
      FSession.UserId := LoginQuery.FieldByName('USER_ID').AsInteger;
      FSession.UserName := UserName;
      FSession.FullName := LoginQuery.FieldByName('FULL_NAME').AsString;
      FSession.RoleCode := LoginQuery.FieldByName('ROLE_CODE').AsString;
      Commit;
      Result := True;
    end
    else
    begin
      Rollback;
      raise Exception.Create(LoginQuery.FieldByName('MSG').AsString);
    end;
  finally
    LoginQuery.Free;
  end;
end;

procedure TNsDatabase.Logout;
var
  Q: TIBQuery;
begin
  if FSession.Token = '' then Exit;
  Q := NewQuery;
  try
    Q.SQL.Text := 'EXECUTE PROCEDURE SP_LOGOUT(:P_TOKEN)';
    Q.ParamByName('P_TOKEN').AsString := FSession.Token;
    Q.Open;
  finally
    Q.Free;
  end;
  Commit;
  FillChar(FSession, SizeOf(FSession), 0);
end;

function TNsDatabase.CallMutating(const ProcName, ActionName: string;
  const ParamNames: array of string;
  const Params: array of Variant): Boolean;
var
  Q: TIBQuery;
  I: Integer;
  SQLText: string;
begin
  Result := False;
  SQLText := 'EXECUTE PROCEDURE ' + ProcName;
  if Length(Params) > 0 then
  begin
    SQLText := SQLText + '(';
    for I := Low(Params) to High(Params) do
    begin
      if I > Low(Params) then SQLText := SQLText + ',';
      SQLText := SQLText + ':' + ParamNames[I];
    end;

    function TNsDatabase.StartBatch(const JobName: string): Integer;
    var
      Q: TIBQuery;
    begin
      Result := 0;
      Q := NewQuery;
      try
        Q.SQL.Text := 'EXECUTE PROCEDURE SP_BATCH_BEGIN(:P_TOKEN, :P_JOB)';
        Q.ParamByName('P_TOKEN').AsString := FSession.Token;
        Q.ParamByName('P_JOB').AsString := JobName;
        Q.Open;
        if Q.FieldByName('OK_FLAG').AsInteger <> 1 then
        begin
          Rollback;
          raise Exception.Create(Q.FieldByName('MSG').AsString);
        end;
        Result := Q.FieldByName('OUT_BATCH_ID').AsInteger;
        Commit;
      finally
        Q.Free;
      end;
    end;
    SQLText := SQLText + ')';
  end;
  Q := NewQuery;
  try
    Q.SQL.Text := SQLText;
    for I := Low(Params) to High(Params) do
      Q.ParamByName(ParamNames[I]).Value := Params[I];
    Q.Open;
    if (Q.FieldCount > 0) and (Q.FieldByName('OK_FLAG').AsInteger = 1) then
    begin
      Commit;
      Result := True;
    end
    else
    begin
      Rollback;
      raise Exception.Create(Q.FieldByName('MSG').AsString);
    end;
  finally
    Q.Free;
  end;
end;

procedure TNsDatabase.FillGrid(const SQLText: string; const DataSet: TIBQuery);
begin
  if DataSet.Database = nil then
  begin
    DataSet.Database := FDatabase;
    DataSet.Transaction := FTransaction;
  end;
  DataSet.Close;
  DataSet.SQL.Text := SQLText;
  DataSet.Open;
end;

procedure TNsDatabase.FillProcedure(const ProcName: string;
  const DataSet: TIBQuery;
  const ParamNames: array of string;
  const Params: array of Variant);
var
  I: Integer;
begin
  DataSet.Database := FDatabase;
  DataSet.Transaction := FTransaction;
  DataSet.Close;
  DataSet.SQL.Text := 'SELECT * FROM ' + ProcName;
  if Length(Params) > 0 then
  begin
    DataSet.SQL.Text := DataSet.SQL.Text + '(';
    for I := Low(Params) to High(Params) do
    begin
      if I > Low(Params) then DataSet.SQL.Text := DataSet.SQL.Text + ',';
      DataSet.SQL.Text := DataSet.SQL.Text + ':' + ParamNames[I];
    end;
    DataSet.SQL.Text := DataSet.SQL.Text + ')';
  end;
  for I := Low(Params) to High(Params) do
    DataSet.ParamByName(ParamNames[I]).Value := Params[I];
  DataSet.Open;
end;

end.
