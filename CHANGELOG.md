# Not released yet

- A window with the mailboxes of all your characters: each mail with its gold, items and the time it has left. Open it from the second tab on the side of the inbox, from Settings, or anywhere with /pm mail. The search box finds an item in all of them.
- The game never shows another character's mail, so you see each mailbox as it was the last time that character had it open. Open it once on each character to fill the window.
- Fill mail, Post in the queue window and Take in the inbox list are bigger and have their own row. Choose none and Take gold are below Take.
- Buttons with nothing to do are grey. A click on Fill mail, Post, Take, Clear or Undo still says why. Clear, From groups, Export and Undo used to disappear.
- Settings shows which of its two lists is open, and the Groups button is marked while its page is open.
- Headings have a dark band and some space above them, and names have the same text size in every list.
- Tooltips start with what something is, such as a character's class and whether they are in your guild. The clicks are listed below that, and three or more wait until you hold Shift.
- The tooltip follows when you scroll a list.

# Postmann 1.5.1

- When you take items from the inbox list, the number in chat is now what your bags gained. Before, a stack could be counted twice, so it could say 53 when you got 40. The mail and gold totals from All Sold, Open ticked, Take gold and the others are checked the same way.

# Postmann 1.5.0

- Postmann warns about mail with items or gold that is about to run out. When you log in, chat names how many mails run out within 3 days on that character and on your others, and when the first one does. In the list, those characters get the time left in red after their name, with the details in the tooltip.
- The game only shows how long mail has left while the mailbox is open, so each character's mail is known from the last time you opened its mailbox. If you have more than 50 mails, the oldest aren't shown, and the warning says so.
- The number of days (1, 3 or 7) or off is under Inbox in Settings.
- /pm mailtest warns as if all mail ran out within 31 days, to see the warnings with your mail as it is. /pm mailtest again or /reload ends it.

# Postmann 1.4.1

- Loads on the Midnight 12.2.0 PTR.

# Postmann 1.4.0

- The round picture in the corner of the mail window counts down to the next time the game checks for new mail, with a shadow like a spell on cooldown. That is every 15 seconds. At zero Postmann asks for the mail, so new mail shows up without closing the mailbox.
- The line above the mails no longer shows how many are ticked, to make room. The arrow beside Open All still shows it.
- Postmann now also runs on Retail. Names are kept with their realm, and your own realm is left out where names are shown. The list only shows people on your realm and the realms connected to it, since mail can't reach the others. Your own characters show up again after you log in on each of them once.

# Postmann 1.3.0

- A mail with only gold gets the amount as its subject, like 12g 50s. A subject you write yourself is left alone. It can be turned off in Settings.
- In the queue, click the number beside an item to send only some of it. The last part is split off a stack into an empty bag slot, so you need one free. The amount goes down as mails go out, and the next time you queue the same item for the same name it has the same amount.
- A tab on the side of the inbox lists every item in your mail. Click items to choose them, click the number to choose how many, then press Take. Shift-click takes an item at once. Mail gives whole stacks, so you can get a few more than the number. COD and GM mail is left out. When you ask for a number, it takes the stacks that come closest to it.
- The item list has a search box, and Take gold takes the gold out of your mail and leaves the items.
- Names of people in your guild get their class color in the list. Postmann remembers it, so the color stays if they leave the guild.

# Postmann 1.2.0

- Every mail in the inbox has a box to tick. The arrow beside Open All can open the ticked mail or send it back. Shift-click a box to tick the whole page. Only mail from players can be returned.
- Above the mails you see how many there are, and when the inbox is full, how many are shown and how many are waiting.
- The boxes can be turned off in Settings.

# Postmann 1.1.1

- Minimized, the list is a tab on the side of the mail window instead of a bar. Click it to open the list again.

# Postmann 1.1.0

- Subgroups: put groups under another group, for example Leather and Crafted under Leatherworking. Press New sub, or drag a group onto another one. Ticking a group ticks its subgroups too, and you can tick them one by one.
- Exporting a group takes its subgroups along, and importing makes them again.
- A queue: choose a name and put things in it away from a mailbox (`/pm queue`). At the mailbox, Post queue fills the mails one after the other, and items leave the queue when they are sent.
- A settings window with the never-mail list, opened with `/pm` or the Settings button. `/pm groups` opens the groups window and `/pm queue` the queue.
- The settings window also shows every name with its groups, so you can change them away from a mailbox.
- The Inbox tab shows how much gold is in your mail.
- Esc closes the groups window, the settings and the Open All menu.

# Postmann 1.0.0

The first release.

- The recipient stays after you send, and comes back the next time you open Send Mail.
- A list beside the mail window with your favorites, your own characters and the last 15 people you sent to.
- Alt + right-click in your bags adds all stacks of an item. Ctrl + right-click adds everything of the same kind. With more than 12 stacks, the next ones are added after you press Send.
- A never-mail list for items that should stay in your bags.
- Groups of items with your own names, ticked for each recipient. Drag and drop, search, undo, and import and export by item ID.
- A menu beside Open All for sold, bought, cancelled, expired and other mail.
- A warning the first time you send to a new name.
- Two looks: the game's own style and a flat modern one.
