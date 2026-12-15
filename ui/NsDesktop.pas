unit NsDesktop;

{ Main VCL shell. It is deliberately a thin UI: NsDb calls Firebird procedures
  and the procedures enforce authorization, validation and audit. }

{$IFDEF FPC}{$MODE DELPHI}{$H+}{$ENDIF}

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, Dialogs,
  StdCtrls, ComCtrls, Grids, DB, DBGrids, IBQuery, IBDatabase, IniFiles,
  NsDb;

type
  TMainForm = class(TForm)
  private
    FDatabase: TNsDatabase;
    FLoginPanel: TPanel;
    FLoginName, FLoginPassword: TEdit;
    FLoginButton: TButton;
    FStatus: TStatusBar;
    FPages: TPageControl;
    FCustomerGrid, FPolicyGrid, FClaimGrid, FInvoiceGrid,
      FReportGrid, FAuditGrid, FBatchGrid: TDBGrid;
    FCustomerData, FPolicyData, FClaimData, FInvoiceData,
      FReportData, FAuditData, FBatchData: TIBQuery;
    FCustomerSource, FPolicySource, FClaimSource, FInvoiceSource,
      FReportSource, FAuditSource, FBatchSource: TDataSource;
    FSearch: TEdit;
    FSearchButton, FBindButton, FClaimButton, FPaymentButton,
      FRefreshButton, FLogoutButton, FRunBatchButton: TButton;
    procedure BuildLayout;
    procedure LoginClick(Sender: TObject);
    procedure LogoutClick(Sender: TObject);
    procedure SearchClick(Sender: TObject);
    procedure BindClick(Sender: TObject);
    procedure NewClaimClick(Sender: TObject);
    procedure PaymentClick(Sender: TObject);
    procedure RefreshClick(Sender: TObject);
    procedure RunBatchClick(Sender: TObject);
    procedure ConfigureDataSources;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

var
  MainForm: TMainForm;

implementation

constructor TMainForm.Create(AOwner: TComponent);
var
  Ini: TIniFile;
  DBName, UserName, Password, Charset: string;
begin
  inherited Create(AOwner);
  Caption := 'Northstar Property Insurance - Synthetic Demo';
  Width := 1024;
  Height := 768;
  Position := poScreenCenter;

  FDatabase := TNsDatabase.Create;
  Ini := TIniFile.Create(ExtractFilePath(Application.ExeName) + 'northstar.ini');
  try
    DBName := Ini.ReadString('Database', 'DatabaseName',
      'localhost:C:\Northstar\northstar_demo.fdb');
    UserName := Ini.ReadString('Database', 'UserName', 'SYSDBA');
    Password := Ini.ReadString('Database', 'Password', '');
    Charset := Ini.ReadString('Database', 'Charset', 'WIN1252');
  finally
    Ini.Free;
  end;
  FDatabase.Configure(DBName, UserName, Password, Charset);
  BuildLayout;
  try
    FDatabase.Connect;
  except
    on E: Exception do
      FStatus.SimpleText := 'Database unavailable: ' + E.Message;
  end;
end;

destructor TMainForm.Destroy;
begin
  FDatabase.Free;
  inherited Destroy;
end;

procedure TMainForm.ConfigureDataSources;
begin
  FCustomerData := TIBQuery.Create(Self);
  FPolicyData := TIBQuery.Create(Self);
  FClaimData := TIBQuery.Create(Self);
  FInvoiceData := TIBQuery.Create(Self);
  FReportData := TIBQuery.Create(Self);
  FAuditData := TIBQuery.Create(Self);
  FBatchData := TIBQuery.Create(Self);
  FCustomerSource := TDataSource.Create(Self);
  FPolicySource := TDataSource.Create(Self);
  FClaimSource := TDataSource.Create(Self);
  FInvoiceSource := TDataSource.Create(Self);
  FReportSource := TDataSource.Create(Self);
  FAuditSource := TDataSource.Create(Self);
  FBatchSource := TDataSource.Create(Self);
  FCustomerSource.DataSet := FCustomerData;
  FPolicySource.DataSet := FPolicyData;
  FClaimSource.DataSet := FClaimData;
  FInvoiceSource.DataSet := FInvoiceData;
  FReportSource.DataSet := FReportData;
  FAuditSource.DataSet := FAuditData;
  FBatchSource.DataSet := FBatchData;
end;

procedure TMainForm.BuildLayout;
  procedure AddTab(const Name: string): TTabSheet;
  begin
    Result := TTabSheet.Create(FPages);
    Result.PageControl := FPages;
    Result.Caption := Name;
  end;
var
  Tab: TTabSheet;
begin
  FStatus := TStatusBar.Create(Self);
  FStatus.Parent := Self;
  FStatus.SimplePanel := True;

  FLoginPanel := TPanel.Create(Self);
  FLoginPanel.Parent := Self;
  FLoginPanel.Align := alClient;
  FLoginName := TEdit.Create(FLoginPanel);
  FLoginName.Parent := FLoginPanel;
  FLoginName.SetBounds(260, 180, 220, 21);
  FLoginPassword := TEdit.Create(FLoginPanel);
  FLoginPassword.Parent := FLoginPanel;
  FLoginPassword.SetBounds(260, 220, 220, 21);
  FLoginPassword.PasswordChar := '*';
  FLoginButton := TButton.Create(FLoginPanel);
  FLoginButton.Parent := FLoginPanel;
  FLoginButton.Caption := 'Sign In';
  FLoginButton.SetBounds(260, 260, 220, 30);
  FLoginButton.OnClick := LoginClick;

  FPages := TPageControl.Create(Self);
  FPages.Parent := Self;
  FPages.Align := alClient;
  FPages.Visible := False;
  ConfigureDataSources;

  Tab := AddTab('Customers');
  FCustomerGrid := TDBGrid.Create(Tab);
  FCustomerGrid.Parent := Tab;
  FCustomerGrid.Align := alClient;
  FCustomerGrid.DataSource := FCustomerSource;
  FSearch := TEdit.Create(Tab);
  FSearch.Parent := Tab;
  FSearch.Align := alTop;
  FSearchButton := TButton.Create(Tab);
  FSearchButton.Parent := Tab;
  FSearchButton.Caption := 'Search';
  FSearchButton.Align := alTop;
  FSearchButton.OnClick := SearchClick;

  Tab := AddTab('Policies');
  FPolicyGrid := TDBGrid.Create(Tab);
  FPolicyGrid.Parent := Tab;
  FPolicyGrid.Align := alClient;
  FPolicyGrid.DataSource := FPolicySource;
  FBindButton := TButton.Create(Tab);
  FBindButton.Parent := Tab;
  FBindButton.Caption := 'Bind selected policy';
  FBindButton.Align := alTop;
  FBindButton.OnClick := BindClick;

  Tab := AddTab('Claims');
  FClaimGrid := TDBGrid.Create(Tab);
  FClaimGrid.Parent := Tab;
  FClaimGrid.Align := alClient;
  FClaimGrid.DataSource := FClaimSource;
  FClaimButton := TButton.Create(Tab);
  FClaimButton.Parent := Tab;
  FClaimButton.Caption := 'Refresh claims';
  FClaimButton.Align := alTop;
  FClaimButton.OnClick := NewClaimClick;

  Tab := AddTab('Billing');
  FInvoiceGrid := TDBGrid.Create(Tab);
  FInvoiceGrid.Parent := Tab;
  FInvoiceGrid.Align := alClient;
  FInvoiceGrid.DataSource := FInvoiceSource;
  FPaymentButton := TButton.Create(Tab);
  FPaymentButton.Parent := Tab;
  FPaymentButton.Caption := 'Record payment';
  FPaymentButton.Align := alTop;
  FPaymentButton.OnClick := PaymentClick;

  Tab := AddTab('Reports');
  FReportGrid := TDBGrid.Create(Tab);
  FReportGrid.Parent := Tab;
  FReportGrid.Align := alClient;
  FReportGrid.DataSource := FReportSource;
  FRefreshButton := TButton.Create(Tab);
  FRefreshButton.Parent := Tab;
  FRefreshButton.Caption := 'Refresh operational report';
  FRefreshButton.Align := alTop;
  FRefreshButton.OnClick := RefreshClick;

  Tab := AddTab('Audit');
  FAuditGrid := TDBGrid.Create(Tab);
  FAuditGrid.Parent := Tab;
  FAuditGrid.Align := alClient;
  FAuditGrid.DataSource := FAuditSource;

  Tab := AddTab('Batch');
  FBatchGrid := TDBGrid.Create(Tab);
  FBatchGrid.Parent := Tab;
  FBatchGrid.Align := alClient;
  FBatchGrid.DataSource := FBatchSource;
  FRunBatchButton := TButton.Create(Tab);
  FRunBatchButton.Parent := Tab;
  FRunBatchButton.Caption := 'Run renewal batch';
  FRunBatchButton.Align := alTop;
  FRunBatchButton.OnClick := RunBatchClick;

  FLogoutButton := TButton.Create(Self);
  FLogoutButton.Parent := FPages;
  FLogoutButton.Caption := 'Sign Out';
  FLogoutButton.Align := alBottom;
  FLogoutButton.OnClick := LogoutClick;
end;

procedure TMainForm.LoginClick(Sender: TObject);
begin
  if not FDatabase.IsConnected then
  begin
    ShowMessage('Database is not connected.');
    Exit;
  end;
  try
    if FDatabase.Login(Trim(FLoginName.Text), FLoginPassword.Text) then
    begin
      FLoginPanel.Visible := False;
      FPages.Visible := True;
      FStatus.SimpleText := FDatabase.Session.FullName + ' [' +
        FDatabase.Session.RoleCode + ']';
      SearchClick(Self);
    end;
  except
    on E: Exception do ShowMessage(E.Message);
  end;
end;

procedure TMainForm.LogoutClick(Sender: TObject);
begin
  try
    FDatabase.Logout;
  except
    on E: Exception do ShowMessage(E.Message);
  end;
  FPages.Visible := False;
  FLoginPanel.Visible := True;
  FLoginPassword.Clear;
  FStatus.SimpleText := 'Signed out';
end;

procedure TMainForm.SearchClick(Sender: TObject);
begin
  try
    FDatabase.FillProcedure('SP_CUSTOMER_SEARCH',
      FCustomerData,
      ['P_TOKEN', 'P_LAST_PREFIX'],
      [FDatabase.Session.Token, Trim(FSearch.Text)]);
  except
    on E: Exception do ShowMessage(E.Message);
  end;
end;

procedure TMainForm.BindClick(Sender: TObject);
begin
  if FPolicyData.IsEmpty then Exit;
  try
    FDatabase.CallMutating('SP_BIND', 'POLICY_BIND',
      ['P_TOKEN', 'P_POLICY_ID'],
      [FDatabase.Session.Token, FPolicyData.FieldByName('POLICY_ID').AsInteger]);
    FDatabase.FillProcedure('SP_POLICY_SEARCH',
      FPolicyData, ['P_TOKEN', 'P_STATUS', 'P_TEXT'],
      [FDatabase.Session.Token, '', '']);
  except
    on E: Exception do ShowMessage(E.Message);
  end;
end;

procedure TMainForm.NewClaimClick(Sender: TObject);
begin
  try
    FDatabase.FillProcedure('SP_CLAIM_SEARCH',
      FClaimData, ['P_TOKEN', 'P_STATUS', 'P_TEXT'],
      [FDatabase.Session.Token, '', '']);
  except
    on E: Exception do ShowMessage(E.Message);
  end;
end;

procedure TMainForm.PaymentClick(Sender: TObject);
var
  Text: string;
  Cents: Int64;
begin
  if FInvoiceData.IsEmpty then Exit;
  if not InputQuery('Billing', 'Payment amount (minor units/cents):', Text) then Exit;
  Cents := StrToInt64Def(Text, 0);
  try
    FDatabase.CallMutating('SP_PAYMENT_RECORD', 'PAYMENT_RECORD',
      ['P_TOKEN', 'P_INVOICE_ID', 'P_AMOUNT', 'P_METHOD'],
      [FDatabase.Session.Token, FInvoiceData.FieldByName('INVOICE_ID').AsInteger,
       Cents, 'CHEQUE']);
  except
    on E: Exception do ShowMessage(E.Message);
  end;
end;

procedure TMainForm.RefreshClick(Sender: TObject);
begin
  try
    FDatabase.FillProcedure('SP_RPT_OPERATIONS',
      FReportData, ['P_TOKEN'], [FDatabase.Session.Token]);
  except
    on E: Exception do ShowMessage(E.Message);
  end;
end;

procedure TMainForm.RunBatchClick(Sender: TObject);
begin
  ShowMessage('Use batch\NsBatch.exe for transactional batch execution; ' +
    'the desktop does not start a detached process.');
  try
    FDatabase.FillProcedure('SP_BATCH_HISTORY',
      FBatchData, ['P_TOKEN'], [FDatabase.Session.Token]);
  except
    on E: Exception do ShowMessage(E.Message);
  end;
end;

end.
