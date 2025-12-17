import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'pages/login_page.dart';
import 'pages/register_page.dart';
import 'pages/home_page.dart';
import 'pages/add_expense_page.dart';
import 'pages/settings_page.dart';
import 'services/expense_storage.dart';
import 'services/user_storage.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  await ExpenseStorage.init();
  await UserStorage.init();

  runApp(const MyApp());
}


class MyApp extends StatelessWidget {
  const MyApp({super.key});

@override
Widget build(BuildContext context) {
  final startRoute = UserStorage.isLoggedIn() ? '/home' : '/login';

  return MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Expense Tracker',
    theme: ThemeData(
      useMaterial3: true,
    ),
    initialRoute: startRoute,
    routes: {
      '/login': (context) => const LoginPage(),
      '/register': (context) => const RegisterPage(),
      '/home': (context) => const HomePage(),
      '/add-expense': (context) => const AddExpensePage(),
      '/settings': (context) => const SettingsPage(),
    },
  );
}

}
