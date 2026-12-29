#!/bin/bash
# pick.sh "<menu item name>" : open the installed AudioGuard's menu and click that item
osascript -e "tell application \"System Events\" to tell (first process whose unix id is 86069) to tell menu bar item 1 of menu bar 1
click
delay 0.6
click (first menu item of menu 1 whose name is \"$1\")
end tell" 2>&1
