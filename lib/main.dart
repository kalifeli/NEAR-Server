
import 'package:ecoeye_server/ui/screen_server.dart';
import 'package:flutter/material.dart';

void main(){
//Future<void> main() async {

  //WidgetsFlutterBinding.ensureInitialized();
  
  //final soundClassifier = SoundClassifier();

  //await soundClassifier.initialize();


  runApp(const MyApp());
}


class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Demo',
      theme: ThemeData(
        // This is the theme of your application.
        //
        colorScheme: .fromSeed(seedColor: Colors.deepPurple),
      ),
      home: ScreenServer(),
    );
  }
}

