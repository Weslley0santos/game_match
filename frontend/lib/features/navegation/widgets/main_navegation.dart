import 'package:flutter/material.dart';

import '../../../core/session/user_session.dart';
import '../../auth/screens/login_screen.dart';
import '../../chat/screens/conversations_screen.dart';
import '../../friends/screens/friends_screen.dart';
import '../../games/screens/games_screen.dart';
import '../../invites/screens/invites_screen.dart';
import '../../profile/screens/profile_screen.dart';
import '../../swipe/screens/swipe_screen.dart';

enum MainTab {
  rate('Avaliar', 'Avaliar', Icons.style_outlined),
  sharedGames('Jogos em comum', 'Em comum', Icons.videogame_asset_outlined),
  chat('Chat', 'Chat', Icons.chat_bubble_outline),
  invites('Convites', 'Convites', Icons.mail_outline),
  profile('Perfil', 'Perfil', Icons.person_outline);

  const MainTab(this.title, this.label, this.icon);

  final String title;
  final String label;
  final IconData icon;
}

class MainNavigation extends StatefulWidget {
  final MainTab initialTab;

  const MainNavigation({super.key, this.initialTab = MainTab.rate});

  static Future<void> openFriends(BuildContext context) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Amigos')),
          body: const FriendsScreen(),
        ),
      ),
    );
  }

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  final _inviteChanges = ValueNotifier(0);
  late MainTab _currentTab;

  @override
  void initState() {
    super.initState();
    _currentTab = widget.initialTab;
  }

  void _openTab(MainTab tab) => setState(() => _currentTab = tab);

  Future<void> _openFriends() => MainNavigation.openFriends(context);

  void _invalidateInvites() {
    if (mounted) _inviteChanges.value++;
  }

  @override
  void dispose() {
    _inviteChanges.dispose();
    super.dispose();
  }

  void _logout() {
    UserSession.clear();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = switch (_currentTab) {
      MainTab.rate => SwipeScreen(
        onShowSharedGames: () => _openTab(MainTab.sharedGames),
      ),
      MainTab.sharedGames => GamesScreen(inviteChanges: _inviteChanges),
      MainTab.chat => ConversationsScreen(onShowFriends: _openFriends),
      MainTab.invites => InvitesScreen(onInviteChanged: _invalidateInvites),
      MainTab.profile => ProfileScreen(onLogout: _logout),
    };
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(_currentTab.title),
        actions: [
          IconButton(
            tooltip: 'Amigos',
            icon: const Icon(Icons.people_outline),
            onPressed: _openFriends,
          ),
        ],
      ),
      body: page,
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => TextStyle(
              color: states.contains(WidgetState.selected)
                  ? Colors.white
                  : Colors.white70,
              fontSize: 12,
            ),
          ),
        ),
        child: NavigationBar(
          height: 68,
          backgroundColor: const Color(0xFF17161B),
          indicatorColor: Colors.deepPurple,
          selectedIndex: _currentTab.index,
          onDestinationSelected: (index) => _openTab(MainTab.values[index]),
          destinations: [
            for (final tab in MainTab.values)
              NavigationDestination(
                icon: Icon(
                  tab.icon,
                  color: _currentTab == tab ? Colors.white : Colors.white70,
                ),
                label: tab.label,
                tooltip: tab.title,
              ),
          ],
        ),
      ),
    );
  }
}
