Option Explicit

Dim shell, files, root, assistant, powershell, command, errorMessage
Set shell = CreateObject("WScript.Shell")
Set files = CreateObject("Scripting.FileSystemObject")
root = files.GetParentFolderName(WScript.ScriptFullName)
assistant = files.BuildPath(root, "scripts\Assistente-Instalacao.ps1")

If Not files.FileExists(assistant) Then
    MsgBox "Extraia todos os arquivos do projeto na mesma pasta e tente novamente.", vbExclamation, "My Jarvis Wallpaper"
    WScript.Quit 1
End If

powershell = shell.ExpandEnvironmentStrings("%SystemRoot%") & "\System32\WindowsPowerShell\v1.0\powershell.exe"
command = Chr(34) & powershell & Chr(34) & _
    " -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File " & Chr(34) & assistant & Chr(34) & " -Desinstalar"

' O Windows Script Host inicia o assistente sem abrir um prompt.
On Error Resume Next
shell.Run command, 0, False
If Err.Number <> 0 Then
    errorMessage = Err.Description
    On Error GoTo 0
    MsgBox "Falha ao abrir o assistente." & vbCrLf & errorMessage, vbExclamation, "My Jarvis Wallpaper"
    WScript.Quit 1
End If
On Error GoTo 0
