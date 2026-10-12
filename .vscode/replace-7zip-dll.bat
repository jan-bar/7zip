taskkill /F /IM explorer.exe
set "z7ip=%~dp07-zip.dll"
regsvr32 /u "%z7ip%"
move /y "%z7ip%.tmp" "%z7ip%"
regsvr32 "%z7ip%"
explorer.exe
