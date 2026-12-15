program PropertyInsuranceDelphi7;

{$IFDEF FPC}{$MODE DELPHI}{$APPTYPE GUI}{$ENDIF}

uses
  Forms,
  NsDb in 'src\NsDb.pas',
  NsCrypto in 'src\NsCrypto.pas',
  NsMoney in 'src\NsMoney.pas',
  NsRules in 'src\NsRules.pas',
  NsDesktop in 'ui\NsDesktop.pas';

{$R *.res}

begin
  Application.Initialize;
  Application.Title := 'Northstar Property Insurance';
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
