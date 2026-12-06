Option Explicit

Dim shell, files, root, runtime, command, result
Set shell = CreateObject("WScript.Shell")
Set files = CreateObject("Scripting.FileSystemObject")
root = files.GetParentFolderName(WScript.ScriptFullName)
shell.CurrentDirectory = root
runtime = shell.ExpandEnvironmentStrings("%SystemRoot%") & "\System32\WindowsPowerShell\v1.0\powershell.exe"
command = Chr(34) & runtime & Chr(34) & _
    " -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File " & _
    Chr(34) & files.BuildPath(root, "aplicacao\ColetarMetricas.ps1") & Chr(34)

' Espera o coletor terminar antes de tentar recupera-lo.
Do
    result = shell.Run(command, 0, True)
    If result = 23 Then WScript.Quit 0
    WScript.Sleep 5000
Loop
