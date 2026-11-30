' Abre o Monitor.ps1 sem janela do PowerShell (chamado pela tarefa agendada OLGA_Monitor, elevada)
CreateObject("WScript.Shell").Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""C:\Scripts\Monitor.ps1""", 0, False
