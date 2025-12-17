// lib/services/rate_service.dart

import 'dart:convert';
import 'package:http/http.dart' as http;

class RateService {
  // Petite API publique pour les taux de change
  static const String _endpoint =
      'https://api.exchangerate.host/latest?base=EUR&symbols=MAD';

  /// Récupère le taux de change EUR -> MAD
  static Future<double?> fetchEurToMad() async {
    final uri = Uri.parse(_endpoint);

    final response = await http.get(uri);

    if (response.statusCode != 200) {
      // Erreur côté serveur ou réseau
      return null;
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final rates = data['rates'] as Map<String, dynamic>?;
    final mad = rates?['MAD'] as num?;

    return mad?.toDouble();
  }
}
