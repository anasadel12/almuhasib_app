import 'dart:io';

import 'package:flutter/material.dart';

class AppLogoWidget extends StatelessWidget {
  final String logoPath;
  final double size;
  final double borderRadius;

  const AppLogoWidget({
    super.key,
    required this.logoPath,
    this.size = 44,
    this.borderRadius = 10,
  });

  @override
  Widget build(BuildContext context) {
    final hasCustom = logoPath.isNotEmpty && File(logoPath).existsSync();
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: hasCustom
          ? Image.file(
              File(logoPath),
              width: size,
              height: size,
              fit: BoxFit.cover,
            )
          : Image.asset(
              'assets/images/default_logo.png',
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                width: size,
                height: size,
                color: Colors.white24,
                child: Icon(Icons.calculate, size: size * 0.6, color: Colors.white),
              ),
            ),
    );
  }
}
