# Feature: Couple games

Games the partners play together, live or at their own pace. All seven games are playable: Tic-Tac-Toe, Would you rather, How well do you know me?, Conversation cards, Slap fight, Pen fight and Delivery race, built on one session model.

## Screen: Games hub (/games)
Opened from the Home "Games" pill and the Activity tab → Couple games. Lists every game with its status: start a game, your turn, or waiting for your partner. 

## Screen: Tic-Tac-Toe (/games/tic-tac-toe)
Start a game, tap a cell on your turn. The starter is X. The board updates live on both phones; if the partner is away, the game waits for them and they get one "your turn" push. Either partner can end the game; a finished game shows its result and "Play again".

## Screen: Would you rather (/games/would-you-rather)
Starting a game deals 10 questions from the bank (`lib/core/constants/game_content.dart`, append-only: a game stores indexes). Each partner answers A or B at their own pace. Your partner's pick for a question is shown only once you have answered it; matches are counted. The game finishes by itself when both have answered everything (or either ends it). The partner is told once, when you answer your last question.

## Screen: How well do you know me? (/games/quiz)
Starting a game deals 8 topics (`quizQuestions`, append-only, 4 options each). Per topic you pick your own answer, then guess your partner's; both are sent together as one sealed row `{self, guess}`. That keeps the server rule simple: the partner's row for a round is only returned once you have submitted the same round, so you can never see their answer before you have guessed. Scores: how many of their answers you guessed and how many of yours they guessed (`QuizScoring`). Finishes by itself when both are through all rounds; the partner is told once, on your last round.

## Screen: Conversation cards (/games/cards)
A shared deck of 15 cards (talk, truth or dare, from `conversationCards`, append-only) dealt when the game starts. Both phones show the same card; either partner taps "Next card" (the last one says "Finish"). The position is stored in the session state and changed with `update_game_state`, which needs no turn but does name the version, so two taps at once cannot both win (the loser sees the real card and a short message). "Share in chat and talk" (shown under a card) opens the chat and sends the card as the first message (`ConversationCard.shareText`, e.g. "💬 Conversation: …") through the normal chat send, so it is sealed like any message and the partner gets the usual chat push; the chat route takes the text as `extra`. No answers are stored and there is no push per card; the partner is told once when the game starts.

## Screen: Slap fight (/games/slap)
A playful live game. Either partner starts it; both open the screen and tap the big hand to slap the other. Each slap is a Broadcast `slap` event on the couple channel, so it lands at once on the partner's phone (if they are on the screen) with a shake, a red flash, a heavy haptic and a slap sound (`assets/sounds/slap.wav`, played by `SlapSound`). Both avatars are shown (the partner's on top, yours below): when you slap, your partner's avatar is knocked aside, turns 😵 and shows "Ouch!" with a 💥 on your screen; when they slap you, yours does the same, so each of you sees and hears that the slap landed. The screen shows "Given" and "Taken", counted on the phone since the game was opened (not stored; a new game starts at 0). Slaps are limited to one per 150 ms. Under the hand are two soft buttons, **Hug** 🤗 and **Kiss** 💋, so a slapped partner can answer with love: it is its own Broadcast event `affection` (`{user_id, kind}`; builds that only know slaps ignore it, and it never counts as a slap). The receiver's avatar turns 🥰 and the 🤗 / 💋 floats up over it, with a warm haptic; the giver sees the partner's avatar react the same way and feels a light tap. Limited to one per 150 ms, only while the game runs, nothing stored. The count ("hugs and kisses given / received") is shown on the end screen. Both of you hear a kiss (`assets/sounds/kiss.wav`) or a warm hug (`hug.wav`), played by `AffectionSound`. Both files are synthesized (a soft smack and pop; a swelling low chord with two pats), not recordings, and can be replaced by any WAV of the same name. No push per slap; the partner gets the usual "started a game" push. Either partner can end the game.

## Screen: Pen fight (/games/pen-fight)
A live, turn-taking desk game. Before starting, pick a difficulty (Easy, Normal or Hard); it is stored in the game session (`state.difficulty`) so both partners play the same level. Either partner starts it; both must have the screen open (each phone announces the screen on Presence, and also says `hello`/`here`/`bye` over the channel; flicks are disabled and "Waiting for <name>…" is shown until the partner is there). Each player has a pen on a shared desk (you at the bottom, your partner at the top on both screens). On your turn, press your pen, pull back like a slingshot (a dotted line shows direction and power) and let go. A pen whose centre leaves the desk has fallen: its owner loses the round, and they start the next one ("Next round"). If both pens fall it is a draw (no point). There is no match limit: rounds and the running score go on until either partner ends the game. The player who started the game goes first.

Difficulty (`PenDifficulty`): Easy has one rubber (a fixed round obstacle that pens bounce off) in the middle and long flicks; Normal has two rubbers and shorter flicks; Hard has three rubbers, a slipperier desk and the shortest flicks. A flick travels a fraction of the desk, so a round takes several turns of setting up shots. Obstacle layouts are symmetric about the centre of the desk, so both players see the same desk.

How it stays in step: the rules and physics are pure Dart (`lib/domain/games/pen_fight.dart`): a fixed 1/60 s step, friction, and an equal-mass collision. The flicker broadcasts a `pen` event with the flick (both pens, from its own side); the partner turns it around and plays the same simulation locally, so both see the motion. When the flicker's pen has stopped it sends `settled` with the final positions, which the partner snaps to (so small floating-point differences never decide a round). If `settled` does not arrive within 3 s the phone trusts its own result. A flick or `settled` that arrives twice is used once (`seq`). Hits play a tap (`assets/sounds/pen_tap.wav`, `PenSound`) and a haptic. Nothing is stored per flick; the session row only puts the game in the hub and sends the usual "started a game" push. Either partner can end the game.

## Screen: Delivery race (/games/race)
Sound effects (engine, countdown, pick-up, steal, crash and horn, win and lose) are synthesized WAV files `assets/sounds/race_*.wav`, played by `RaceSound`; the speaker button in the header mutes them for this visit. The art is all drawn by `race_painter.dart`.

A live top-down scooter game in a small town (a grid of streets with blocks of buildings, fixed in `Town`). Drag anywhere to steer (a floating joystick). The camera follows your scooter, a mini map shows the whole town and an arrow points to what you need next.

One parcel waits at one of three kitchens. Ride to it to pick it up, then take it to the marked house; **the first delivery wins the round**. Ride into the rider carrying it to steal it. After it changes hands it cannot be stolen for 2 s, and the rider who lost it stalls for 0.75 s. A loaded scooter is a little slower. Five cars drive fixed routes; hitting one stops you for 1 s.

- **Live**: one partner taps "Invite to a race" (the usual "started a game" push). With both on the screen, either taps "Start": both get a 3 s countdown with the same kitchen, house and start point (from a seed). The score counts wins while the screen is open. Either partner can end the game.
- **Practice**: ride a round alone; no session, no push.

How it stays in step: the phone that pressed Start is the host and the only one that changes the parcel. Both send their position over the `race` Broadcast event about 5 times a second; the host's messages carry the parcel, the other phone's carry what it claims (pick up, steal, deliver) with the parcel revision it saw, so a claim made on old news is refused. Each phone judges a steal by what is on its own screen. Reports are numbered (a late one is not used) and carry the rider's last movement, so the other phone keeps the scooter moving between them. Nothing is stored per ride.

When a round stops: a partner who leaves the screen ends it at once; one who is not heard from for 5 s (app in the background, another screen on top, connection lost) ends it too, and is told so. Neither counts as a win. The ride and its sounds pause whenever the race is not the screen on top. A new start from the partner replaces a running round; one that arrives while the race is out of sight is turned down. Coming back to the race announces it again, and an unchanged Presence answer never overrides the partner's own `hello`.

## Behaviour
- One running game per kind per couple. Both pressing "Start" lands in the same game (`start_game` returns the running one).
- A move names the version it was made on; a stale or out-of-turn move is rejected and the screen shows the real state.
- Starting a game counts toward the day streak. The partner gets a push (`NotifType.game`, own "Games" alert-sound group) when a game starts (not when they join one already running), when it finishes, and for Tic-Tac-Toe when it becomes their turn *and they are not looking at the board*. Looking at the board is announced on the couple channel's Presence as screen `game_tic_tac_toe` (like Touch and Canvas); it is withdrawn when the screen closes or the app goes to the background. Before the first Presence sync the app cannot tell, and sends the push. The decision runs after the move is saved, so it never slows a move down.
- Needs a connection to move; nothing is queued offline.

## Data
- Migrations: `supabase/migrations/couple_games.sql` (apply after `e2ee_content_text.sql`), then `couple_games_hardening.sql`, then `couple_games_slap.sql` (adds `slap` to the allowed game types; no new table or RPC), then `couple_games_pen_fight.sql` (adds `pen_fight` the same way).
- `game_sessions`: public state of a game, turn, version. Clients can only select (RLS `is_couple_member`); all writes go through `start_game`, `make_move`, `update_game_state` (a shared change with no turn), `finish_game`.
- `game_answers`: sealed (`enc`) per-round answers for the later quiz games; own rows readable, the partner's only through `get_game_answers` once you answered that round. Written by `submit_game_answer`. Used by Would you rather and the quiz: each answer is sealed with the couple key, bound to game, author and round. Answering needs the couple key (Profile → Security).
- The server enforces turn order and versions, not the game rules (the two partners trust each other).
- Answers (`submit_game_answer`) are accepted only for the quiz and Would you rather, strictly in order (round = how many you have answered) and inside the deck, up to 1000 rounds. This stops a player unlocking the partner's answer for a round they have not reached; resending a round already sent is a no-op. `update_game_state` works for Conversation cards only. Reading a game needs an active couple.
- Disconnect and account deletion remove the games (`disconnect_couple`, `delete_my_account` re-created).

## Code
- `lib/domain/games/tic_tac_toe.dart` (rules), `lib/domain/entities/game_session.dart`, `IGameRepository`
- `lib/data/repositories/game_repository.dart`, `lib/data/models/game_session_model.dart`
- `lib/presentation/features/games/` (`GamesBloc`, `TicTacToeBloc`, hub and game screens)
- `lib/presentation/features/games/bloc/would_you_rather_bloc.dart`, `screens/would_you_rather_screen.dart`, `GameAnswer`, `GameRepository.submitAnswer/getAnswers`
- `lib/presentation/features/games/bloc/quiz_bloc.dart`, `screens/quiz_screen.dart`, `lib/domain/games/quiz_scoring.dart`
- `lib/presentation/features/games/bloc/cards_bloc.dart`, `screens/cards_screen.dart`
- `lib/presentation/features/games/bloc/slap_bloc.dart`, `screens/slap_screen.dart`, `ISlapRepository` / `SlapRepository` (Broadcast only), `lib/core/services/slap_sound.dart` (needs `audioplayers`)
- `lib/domain/games/pen_fight.dart` (rules, physics, channel messages), `lib/presentation/features/games/bloc/pen_fight_bloc.dart`, `screens/pen_fight_screen.dart`, `IPenFightRepository` / `PenFightRepository` (Broadcast only), `lib/core/services/pen_sound.dart`
- Tests: `test/domain/pen_fight_test.dart`, `test/presentation/pen_fight_bloc_test.dart`, `test/presentation/slap_bloc_test.dart`, `test/domain/tic_tac_toe_test.dart`, `test/presentation/tic_tac_toe_bloc_test.dart`, `test/presentation/would_you_rather_bloc_test.dart`, `test/presentation/quiz_bloc_test.dart`, `test/presentation/cards_bloc_test.dart`, `test/domain/quiz_scoring_test.dart`

- Delivery race: migration `couple_games_race.sql` adds the `race` game type; `couple_games_race_drop_runs.sql` removes the best-run table of the earlier lane race. Nothing but the game session is stored.
- Delivery race code: `lib/domain/games/delivery_race.dart` (town, rules, messages), `lib/presentation/features/games/bloc/race_bloc.dart`, `screens/race_screen.dart`, `IRaceRepository` / `RaceRepository` (Broadcast only); tests `test/domain/delivery_race_test.dart`, `test/presentation/race_bloc_test.dart`

## Old sessions are cleared
Starting a new game (`start_game`) deletes the couple's finished sessions, and their `game_answers` with them (cascade), so only the latest game is kept. A game still running is never touched. Migration `games_keep_one_session.sql`.
