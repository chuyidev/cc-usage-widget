Set shell = CreateObject("WScript.Shell")
Set fs = CreateObject("Scripting.FileSystemObject")
folder = fs.GetParentFolderName(WScript.ScriptFullName)
mode = ""
If WScript.Arguments.Count > 0 Then
    If WScript.Arguments(0) = "--tray" Then mode = " -StartInTray"
    If WScript.Arguments(0) = "--settings" Then mode = " --settings"
End If
shell.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File """ & folder & "\Window.ps1""" & mode, 0, False
