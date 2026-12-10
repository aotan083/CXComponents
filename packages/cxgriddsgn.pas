{ This file was automatically created by Lazarus. Do not edit!
  This source is only used to compile and install the package.
 }

unit cxgriddsgn;

{$warn 5023 off : no warning about unused units}
interface

uses
  uCgridsReg, uCeditReg, uCsheetReg, LazarusPackageIntf;

implementation

procedure Register;
begin
  RegisterUnit('uCgridsReg', @uCgridsReg.Register);
  RegisterUnit('uCeditReg', @uCeditReg.Register);
  RegisterUnit('uCsheetReg', @uCsheetReg.Register);
end;

initialization
  RegisterPackage('cxgriddsgn', @Register);
end.
