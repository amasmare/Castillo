# Castillo Guild Hall

A guild raid planner for **World of Warcraft: Forever**: sign-ups, team building, one-click invites and a gear roster, synced live between guild members. Type `/castillo` (or `/cas`) in game to open it.

## For every member

- **See upcoming raids** with date, time (in your own local time) and a countdown.
- **Sign up in one click**: Tank, Healer, Melee, Ranged, Tentative or Absent.
- **See your team** as soon as the raid leaders place you.
- **Roster**: everyone in the guild who uses the addon, with class, level and item level.

## For raid leaders

- **Create raids** with name, date, time, team size and one or two teams.
- **Build teams** with a click, or press **Auto-balance** to split tanks, healers and damage dealers evenly by item level.
- **Role check** on each team: tanks and healers against the target for that raid size, plus the average item level.
- **Invite a whole team** with one button; the group is converted to a raid automatically.
- **Import teams** from a text code, for guilds that plan outside the game.
- **Real attendance**: while a leader is in the raid group, the addon notes who is actually there (every few minutes and on each boss kill), or press **Record attendance**. The Attendance page shows who showed up, who was placed but missing, and each player's rate.

## Who can change things

- The guild master and officer ranks can always create raids and build teams.
- Officers can name other members as raid leaders on the Raid leaders page.
- The guild master chooses how many ranks count as officers.
- Every change is checked against the sender's real guild rank, so an ordinary member cannot fake a team change.

## How the sync works

There is no website or server behind this addon. Each member's addon keeps a copy of the guild's raids and passes changes to the others over the game's hidden guild addon channel. Members who are online see changes within a second or two; members who log in later catch up automatically. Raids and teams are only accepted from leaders, so a member who logs in while no leader is online receives sign-ups and gear first, and raid changes when a leader is next online.

## Privacy and safety

- The addon **cannot and does not connect to the internet**. WoW addons are not able to.
- It **cannot read files on your computer**, your account details or your chat.
- The only things it shares, and only with your own guild, are your raid sign-ups, your equipped item level and (for leaders) the raids and teams they create.
- It is plain Lua. The whole addon is the files in this repository.

## Install

Copy the `Castillo` folder into `World of Warcraft\_forever_\Interface\AddOns`, then restart the game. If the addon list says it is out of date, tick **Load out of date AddOns**.

## Commands

| Command | What it does |
|---|---|
| `/castillo` or `/cas` | Open or close the window |
| `/cas sync` | Ask the guild for the latest data |
| `/cas leader` | Leader test mode: shows the leader tools on your own screen only. Other members' addons ignore what a test leader does. |

## Files

| File | Purpose |
|---|---|
| `Core.lua` | Data, permissions, guild sync, invites |
| `UI.lua` | The in-game window |
| `SiteData.lua` | Empty by default. A guild's own planning site can write team codes here for leaders to import at `/reload`. |

## License

MIT. See [LICENSE.txt](LICENSE.txt).
