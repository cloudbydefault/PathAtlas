-- PathAtlas beta screenshot UI automation (System Events, demo PID scoped).

on run argv
	if (count of argv) < 1 then error "Missing command" number -1
	set cmd to item 1 of argv
	if cmd is "import-folder" then
		if (count of argv) < 3 then error "import-folder requires PID and path" number -1
		my importFolder((item 2 of argv) as integer, item 3 of argv as text)
	else if cmd is "activate" then
		my activateDemo((item 2 of argv) as integer)
	else if cmd is "resize-window" then
		my resizeWindow((item 2 of argv) as integer)
	else if cmd is "click-sidebar" then
		my clickSidebarSection((item 2 of argv) as integer, item 3 of argv as text)
	else if cmd is "click-static-text" then
		my clickStaticText((item 2 of argv) as integer, item 3 of argv as text)
	else if cmd is "click-button" then
		my clickButton((item 2 of argv) as integer, item 3 of argv as text)
	else if cmd is "menu-rescan" then
		my menuRescanSelectedRoot((item 2 of argv) as integer)
	else if cmd is "select-popup" then
		my selectPopupMenuItem((item 2 of argv) as integer, (item 3 of argv) as integer, item 4 of argv as text)
	else if cmd is "window-id" then
		return my windowId((item 2 of argv) as integer)
	else if cmd is "ui-text" then
		return my uiStaticText((item 2 of argv) as integer)
	else if cmd is "reanalyze" then
		my reanalyzeIfPresent((item 2 of argv) as integer)
	else if cmd is "explain-exists" then
		return my explainAIExists((item 2 of argv) as integer)
	else if cmd is "explain-enabled" then
		return my explainAIEnabled((item 2 of argv) as integer)
	else if cmd is "open-panel-visible" then
		return my openPanelVisible()
	else
		error "Unknown command: " & cmd number -1
	end if
end run

on demoProcess(demoPID)
	tell application "System Events"
		return first process whose unix id is demoPID
	end tell
end demoProcess

on activateDemo(demoPID)
	tell application "System Events"
		set frontmost of my demoProcess(demoPID) to true
	end tell
end activateDemo

on importFolder(demoPID, folderPath)
	tell application "System Events"
		set frontmost of my demoProcess(demoPID) to true
		delay 0.6
		keystroke "o" using {command down, shift down}
		delay 1.0
		my waitForOpenPanel(30)
		keystroke "g" using {command down, shift down}
		delay 0.4
		keystroke folderPath
		keystroke return
		delay 0.5
		keystroke return
		delay 1.0
	end tell
end importFolder

on waitForOpenPanel(timeoutSeconds)
	set waited to 0
	repeat while waited < timeoutSeconds
		if my openPanelVisible() then return
		delay 0.25
		set waited to waited + 0.25
	end repeat
	error "Open panel did not appear within " & timeoutSeconds & " seconds" number -2
end waitForOpenPanel

on openPanelVisible()
	tell application "System Events"
		if exists sheet 1 of window 1 of (first application process whose frontmost is true) then return true
		try
			if exists (window 1 whose subrole is "AXDialog") then return true
		end try
	end tell
	return false
end openPanelVisible

on resizeWindow(demoPID)
	tell application "System Events"
		tell my demoProcess(demoPID)
			if (count of windows) is 0 then error "No PathAtlas window" number -3
			tell window 1
				set size to {1400, 900}
				set position to {120, 60}
			end tell
		end tell
	end tell
end resizeWindow

on clickSidebarSection(demoPID, sectionName)
	tell application "System Events"
		tell my demoProcess(demoPID)
			tell window 1
				set sectionFound to false
				repeat with t in (every static text of window 1)
					try
						if (value of t as text) is sectionName then
							click t
							set sectionFound to true
							exit repeat
						end if
					end try
				end repeat
				if not sectionFound then error "Sidebar section not found: " & sectionName number -4
			end tell
		end tell
	end tell
end clickSidebarSection

on clickStaticText(demoPID, textValue)
	tell application "System Events"
		tell my demoProcess(demoPID)
			click (first static text of window 1 whose value is textValue)
		end tell
	end tell
end clickStaticText

on clickButton(demoPID, buttonName)
	tell application "System Events"
		tell my demoProcess(demoPID)
			click (first button of window 1 whose name is buttonName)
		end tell
	end tell
end clickButton

on menuRescanSelectedRoot(demoPID)
	tell application "System Events"
		tell my demoProcess(demoPID)
			click menu item "Rescan Selected Root" of menu "Scan" of menu bar item "Scan" of menu bar 1
		end tell
	end tell
end menuRescanSelectedRoot

on selectPopupMenuItem(demoPID, popupIndex, itemName)
	tell application "System Events"
		tell my demoProcess(demoPID)
			tell window 1
				set popupList to every pop up button of window 1
				if (count of popupList) < popupIndex then error "Popup index out of range" number -5
				set p to item popupIndex of popupList
				click p
				delay 0.25
				click menu item itemName of menu 1 of p
			end tell
		end tell
	end tell
end selectPopupMenuItem

on windowId(demoPID)
	tell application "System Events"
		return id of window 1 of my demoProcess(demoPID)
	end tell
end windowId

on uiStaticText(demoPID)
	tell application "System Events"
		tell my demoProcess(demoPID)
			return value of every static text of window 1 as text
		end tell
	end tell
end uiStaticText

on reanalyzeIfPresent(demoPID)
	tell application "System Events"
		tell my demoProcess(demoPID)
			if exists (button "Re-analyze" of window 1) then
				click button "Re-analyze" of window 1
			end if
		end tell
	end tell
end reanalyzeIfPresent

on explainAIExists(demoPID)
	tell application "System Events"
		tell my demoProcess(demoPID)
			return exists (button "Explain with AI" of window 1)
		end tell
	end tell
end explainAIExists

on explainAIEnabled(demoPID)
	tell application "System Events"
		tell my demoProcess(demoPID)
			return enabled of button "Explain with AI" of window 1
		end tell
	end tell
end explainAIEnabled
