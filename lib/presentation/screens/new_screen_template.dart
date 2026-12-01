// import 'dart:async';
import 'package:anuncia_mi_llegada/utils/implement_background.dart';
import 'package:flutter/material.dart';
// import 'package:go_router/go_router.dart';

class NewScreenTemplate extends StatelessWidget {

  static const name = '';

  const NewScreenTemplate({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      //Implementación del backgroundColor
      backgroundColor: Colors.transparent,
      body: ImplementBackground(),
    );
  }
}

