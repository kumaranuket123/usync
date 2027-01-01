import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/privacy_policy.dart';
import '../../../shared/widgets/neon_back_button.dart';

/// What Usync is and everything it can do. When a feature is added or removed,
/// update [_sections] so this page stays true.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  /// Read from the installed app, so it always matches pubspec.yaml.
  String _version = '';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _version = 'Version ${info.version} (${info.buildNumber})');
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg1,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
              child: Row(
                children: [
                  const NeonBackButton(),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text('About Usync', style: AppTextStyles.h2.copyWith(fontSize: 24), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Hero(version: _version),
                    for (final section in _sections) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(0, 22, 0, 10),
                        child: Text(section.title, style: AppTextStyles.labelCaps),
                      ),
                      for (final f in section.features) _FeatureCard(f),
                    ],
                    const SizedBox(height: 24),
                    GestureDetector(
                      onTap: () => openPrivacyPolicy(context),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.glass,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.glassBorder),
                        ),
                        child: Row(
                          children: [
                            const Text('🔒', style: TextStyle(fontSize: 18)),
                            const SizedBox(width: 12),
                            Expanded(child: Text('Read our Privacy Policy', style: AppTextStyles.body.copyWith(fontSize: 15))),
                            Text('›', style: TextStyle(color: AppColors.textDim, fontSize: 18)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.version});
  final String version;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.glass,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Column(
        children: [
          const Text('💞', style: TextStyle(fontSize: 40)),
          const SizedBox(height: 8),
          Text('Usync', style: AppTextStyles.h2),
          if (version.isNotEmpty) Text(version, style: AppTextStyles.labelSmall),
          const SizedBox(height: 12),
          Text(
            'A private space for two. Usync keeps you emotionally in sync with your partner, '
            'whether you live together or far apart: draw, touch, share how you feel, answer a '
            'question a day, plan things to do and keep your memories, all in real time.',
            style: AppTextStyles.bodyMuted,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard(this.feature);
  final _Feature feature;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.glass.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.glassBorder.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(color: feature.tint, borderRadius: BorderRadius.circular(12)),
            child: Center(child: Text(feature.emoji, style: const TextStyle(fontSize: 18))),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(feature.title, style: AppTextStyles.body.copyWith(fontSize: 15)),
                const SizedBox(height: 2),
                Text(feature.text, style: AppTextStyles.labelSmall.copyWith(height: 1.45)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Feature {
  const _Feature(this.emoji, this.tint, this.title, this.text);
  final String emoji, title, text;
  final Color  tint;
}

class _Section {
  const _Section(this.title, this.features);
  final String         title;
  final List<_Feature> features;
}

const _pink   = Color(0x1FFF2D78);
const _cyan   = Color(0x1F00D4FF);
const _purple = Color(0x1F9D4EDD);
const _green  = Color(0x1F00E676);
const _gold   = Color(0x1AFFD700);

const _sections = <_Section>[
  _Section('CONNECT', [
    _Feature('🔗', _purple, 'Pairing',
        'Sign in with Google, then pair with your partner using a 4-character invite code that expires after 24 hours. One couple per account.'),
    _Feature('👆', _pink, 'Touch sync',
        'Press and hold to send your touch: your partner\'s phone vibrates in real time, wherever they are. Hold at the same time and you both see it.'),
    _Feature('💭', _purple, 'Moods',
        'Share how you feel with a preset or your own custom mood. Your partner\'s latest mood shows on their Home screen, with a short history below.'),
    _Feature('💞', _pink, 'Mood insights',
        'See how in sync you have been over the last 7 days: the days you shared a similar mood, and the mood each of you shared most.'),
    _Feature('💬', _cyan, 'Question of the day',
        'One question a day for both of you. Your partner\'s answer stays hidden until you have answered too. The questions suit couples who live together or apart.'),
    _Feature('💌', _cyan, 'Private chat',
        'Send texts, photos and voice notes to your partner. Pick several photos at once: they wait above the message box, where you can remove any of them or add a message, and are sent only when you tap send. Open the chat from the Home Chat button or the Activity tab. Everything is encrypted on your phone so only the two of you can read it. Like WhatsApp or Signal, your chat lives on your phone: it is kept there until you delete it, and our server only carries a message until your partner\'s phone has received it. Messages stay until deleted; if you want them to vanish, tap the timer and choose 10 seconds, 1 minute, 5 minutes, 1 hour or 1 day after they have been read (Off is the default). It is the same for both of you. Ticks show sent, delivered and read, and while the chat is open your phone gives a soft pop when you send, a gentle chime when your partner\'s message arrives and very quiet ticks when they start typing, at your system volume. On Android, vibrate mode replaces these with a different vibration for each, and silent mode gives neither. On iPhone the Silent switch mutes the sounds. You see three moving dots just above the message box while your partner is writing a message; only the fact that they are typing is shared, never what they type. Web links in messages open in your browser when you tap them. Use the attach button to send a GIF (up to 5 MB) from your phone; it moves in the chat just like it was sent. On Android you can also share a photo, GIF, audio file, link or text to Usync from another app: it opens the chat with the item ready to send, and nothing is sent until you tap send. A photo stays hidden until your partner taps to reveal it, and a voice note until they play it. Hold a photo or voice note to save it (or tap the download button when a photo is open full screen): a photo goes to your gallery and a voice note to the share sheet. This is not offered when the message was sent with a vanish timer under 1 hour. Chat media (in the chat\'s ⋮ menu) lists the photos, voice notes and links kept on your phone, so you can find them without scrolling the chat. When you have scrolled up, a down arrow takes you back to the newest message and shows how many new ones are waiting. Drag a message to the right to reply to it. Hold any message, photo or voice note to react with an emoji (your latest ones come first, and + takes any emoji from your keyboard); you each have one reaction per message, tap it to take yours back, and it is sent encrypted like a message, without a notification. Hold any message to delete it for yourself, or for both of you if you wrote it, or use the menu to clear the chat on your phone or on both phones. If you lose your phone or reinstall the app, the chat history is gone unless you backed it up (see Chat backup). On Android, screenshots are blocked inside the chat. Your partner is told about a new message, never what it says.'),
    _Feature('☁️', _cyan, 'Chat backup',
        'In Settings, back up your chat to your own Google Drive, when you tap or daily, weekly or monthly (it runs when you open Usync, on Wi-Fi unless you allow mobile data), with or without photos and voice notes. It is encrypted with your couple key, so neither Google nor we can read it. Messages with a vanish timer are never included. On a new phone, restore your keys in Profile → Security, then tap Restore. The backup includes your partner\'s messages too. A message you delete stays in the backup until the next one is made. You can delete the backup on the Chat backup screen, and deleting your account removes it when Drive is still connected.'),
    _Feature('🎮', _gold, 'Couple games',
        'Play together from Home or the Activity tab. Play Tic-Tac-Toe live, taking turns, Would you rather (ten questions, see how you matched), or How well do you know me? (answer about yourself, guess your partner and compare scores), all at your own pace, Conversation cards (turn a shared deck of talk, truth and dare cards together, and share a card in the chat to talk about it), or Slap fight (tap to playfully slap each other live, with a shake and a slap sound on your partner\'s phone, and you see their avatar take the hit; if you are being slapped, answer with a hug or a kiss), or Pen fight (take turns flicking your pen across the desk live, dodging the rubbers in the way; knock your partner\'s pen off the edge to win a round, pick Easy, Normal or Hard, and play as many rounds as you like), or Delivery race (ride your scooter round a little town live, grab the one parcel from the kitchen and be first to get it to the house; bump into your partner to steal it, and watch out for traffic, or practise on your own). Your partner\'s answers stay hidden until you have answered each question too. Games wait for you, and your partner is told when a game starts or finishes, and in Tic-Tac-Toe when it is their turn and they are not looking at the board.'),
    _Feature('🎟️', _cyan, 'Activity',
        'The Activity tab in the bottom bar gathers things to do together in one place: Couple games, your Bucket list and your Relationship timeline.'),
  ]),
  _Section('CREATE AND REMEMBER', [
    _Feature('✏️', _cyan, 'Shared canvas',
        'Draw together live on the same canvas. Save a doodle and your partner is told.'),
    _Feature('🖼️', _pink, 'Memories',
        'Doodles and pictures you save are kept in a private space. Older pictures can be moved to your phone and copied to a "Usync" gallery album.'),
    _Feature('🕰️', _purple, 'Timeline',
        'Your journey in one place: the day you connected, streak milestones, how many days you have been together, and your own special dates (anniversaries, trips) with a countdown and a reminder on the day, yearly if you like.'),
    _Feature('🎯', _cyan, 'Bucket list',
        'A shared list of things you want to do together. Either of you can add items, tick them off and see the progress. Adding works offline.'),
    _Feature('🔥', _gold, 'Streaks',
        'Every day you both do something in the app (a mood, a doodle, a memory, a question, a game, a bucket-list item) keeps your day streak alive.'),
    _Feature('🌸', _pink, 'Cycle',
        'Optional. One of you can choose to track their period from Home, and only themselves: nobody can be signed up by their partner. Log when it starts and ends, and how you feel (symptoms), and the app shows the phase, the days to the next period and ideas for how to help, as estimates and not medical advice. The other partner sees the phase and the symptoms noted for today, and can let the app take on a soft colour that follows it. If you track, you can switch on "Let my partner log for me" (off by default) so your partner can add period starts, ends and symptoms when you forget; you get a notification when they log a start or end, and you can switch it off at any time. Gentle reminders are scheduled on your phone. Entries are encrypted on your phone, so we cannot read them; we can only see who tracks, who wrote an entry, and that an entry was made, and when. Stop tracking, change who tracks, disconnect or delete your account and the entries are permanently deleted.'),
  ]),
  _Section('NEAR OR FAR', [
    _Feature('🏡', _purple, 'Relationship type',
        'Choose Together or Long-distance in your Profile. It is shared with your partner and tailors the daily questions and what you see on Home.'),
    _Feature('✈️', _cyan, 'Long-distance card',
        'For long-distance couples, Home shows how far apart you are and a shared "next time we meet" countdown that either of you can set.'),
    _Feature('📍', _green, 'Location',
        'Optional. Share your last known location and see your partner on a map, or ask for a fresh one. Your partner is always notified when you are located, and you can switch it off any time.'),
  ]),
  _Section('ALWAYS WITH YOU', [
    _Feature('🔔', _pink, 'Notifications',
        'Get a push when your partner does something. In Alert sounds you choose which alerts stay silent. Your list of moments is kept on your phone, not on our servers.'),
    _Feature('📱', _cyan, 'Home-screen widget',
        'On Android, put the Live Doodle widget on your home screen to see your shared drawing without opening the app. Tap it to jump in. Find it under Profile → Widgets.'),
    _Feature('📶', _green, 'Works offline',
        'Moods, dates, doodles and bucket-list items you add without a connection are saved on your phone and sent when you are back online.'),
    _Feature('🎨', _purple, 'Themes',
        'Pick from five themes: Midnight Purple, Lavender Dream, Sunset Glow, Ocean Blue and Neon Pink.'),
  ]),
  _Section('PRIVATE BY DESIGN', [
    _Feature('🔐', _gold, 'App lock',
        'Protect Usync with your fingerprint, face or screen lock. It is handled by your phone; we never see your biometric data.'),
    _Feature('🛡️', _green, 'Only the two of you',
        'Everything you share is visible only to you and your partner. There are no ads and no third-party analytics.'),
    _Feature('🔒', _purple, 'End-to-end encryption',
        'Your moods, question answers, bucket list, next-meet date, memories and pictures, shared drawing, location, cycle entries and timeline dates are locked on your phone with a key only the two of you hold, so even we cannot read them. Notifications on your lock screen never show what you wrote. Things you added before updating are covered as each of you opens the app. A badge on Home shows whether your connection is secured. Check your security code and keep your recovery phrase under Profile → Security.'),
    _Feature('💔', _pink, 'You are in control',
        'Disconnect from your partner or delete your account at any time in Settings. Everything you shared is permanently deleted.'),
  ]),
];
