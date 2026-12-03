
import 'package:ecoeye_server/ui/screen_server.dart';
import 'package:flutter/material.dart';

void main(){
  runApp(const MyApp());
}


class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NEAR Server',
      theme: ThemeData(
        // This is the theme of your application.
        //
        colorScheme: .fromSeed(seedColor: Colors.blue),
      ),
      home: ScreenServer(),
    );
  }
}

