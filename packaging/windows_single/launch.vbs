Option Explicit

' World Funky - single-file launcher.
'
' IExpress extracts this script plus WorldFunky_Payload.zip into a temporary
' folder, then runs this script. The payload is expanded into a persistent
' LocalAppData folder so mods, screenshots and downloaded files survive across
' launches, and the game starts with that folder as its working directory.

Dim fso, shell, scriptDir, localApp, appDir, zipPath, exePath, tarExe, rc

Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("WScript.Shell")

scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)
zipPath = scriptDir & "\WorldFunky_Payload.zip"
localApp = shell.ExpandEnvironmentStrings("%LOCALAPPDATA%")
appDir = localApp & "\WorldFunky\Single"

If Not fso.FolderExists(appDir) Then
	CreateFolderTree appDir
End If

rc = 1
If fso.FileExists(zipPath) Then
	tarExe = shell.ExpandEnvironmentStrings("%SystemRoot%") & "\System32\tar.exe"
	' bsdtar ships with Windows 10 1803+ and Windows 11.
	If fso.FileExists(tarExe) Then
		rc = shell.Run(Quote(tarExe) & " -xf " & Quote(zipPath) & " -C " & Quote(appDir), 0, True)
	End If
End If

exePath = appDir & "\WorldFunky.exe"
If (rc <> 0) Or (Not fso.FileExists(exePath)) Then
	' Fallback for systems where tar.exe is unavailable or damaged.
	If fso.FileExists(zipPath) Then
		rc = shell.Run("powershell.exe -NoProfile -ExecutionPolicy Bypass -Command " & Quote("Expand-Archive -LiteralPath " & PsQuote(zipPath) & " -DestinationPath " & PsQuote(appDir) & " -Force"), 0, True)
	End If
End If

If Not fso.FileExists(exePath) Then
	MsgBox "World Funky could not unpack its game files." & vbCrLf & vbCrLf & _
		"Try running the single-file launcher again, or use the regular folder build.", 16, "World Funky"
	WScript.Quit 1
End If

shell.CurrentDirectory = appDir
shell.Run Quote(exePath), 1, True

' ---------------------------------------------------------------------------

Sub CreateFolderTree(path)
	Dim parent
	parent = fso.GetParentFolderName(path)
	If parent <> "" Then
		If Not fso.FolderExists(parent) Then CreateFolderTree parent
	End If
	If Not fso.FolderExists(path) Then fso.CreateFolder path
End Sub

Function Quote(value)
	Quote = Chr(34) & value & Chr(34)
End Function

Function PsQuote(value)
	PsQuote = "'" & Replace(value, "'", "''") & "'"
End Function
