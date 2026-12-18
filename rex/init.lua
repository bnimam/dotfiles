-- Rex config migrated from Ghostty and iTerm2.

-- Stock session switcher moves from cmd+k to cmd+s.
-- cmd+j / cmd+k move the highlight down / up in any open list (switcher, palette, pickers).
rex.bind("cmd+s", "session.switch")
rex.bind("cmd+j", "client.list.next")
rex.bind("cmd+k", "client.list.previous")
