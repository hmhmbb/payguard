import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'state/app_state.dart';
import 'ui/help_page.dart';
import 'ui/home_page.dart';
import 'ui/info_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(PayGuardApp(state: AppState(prefs)));
}

class PayGuardApp extends StatelessWidget {
  const PayGuardApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'PayGuard',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: Shell(state: state),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key, required this.state});
  final AppState state;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(state: widget.state),
      const HelpPage(),
      InfoPage(state: widget.state),
    ];
    return Scaffold(
      body: SafeArea(child: IndexedStack(index: tab, children: pages)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_rounded), label: '홈'),
          NavigationDestination(icon: Icon(Icons.support_agent_rounded), label: '도움받기'),
          NavigationDestination(icon: Icon(Icons.menu_book_rounded), label: '기준·정보'),
        ],
      ),
    );
  }
}
