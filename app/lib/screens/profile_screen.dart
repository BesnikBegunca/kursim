import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../models.dart';
import '../prefs.dart';
import '../theme.dart';
import 'onboarding_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _prefs = Prefs.instance;
  List<Store> _stores = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _prefs.addListener(_rebuild);
    _load();
  }

  @override
  void dispose() {
    _prefs.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() => setState(() {});

  Future<void> _load() async {
    try {
      final s = await Api.instance.stores();
      if (mounted) setState(() => _stores = s);
    } catch (_) {
      // offline: the list stays empty
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _section(String title, {String? subtitle, required Widget child}) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFECECE7)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(subtitle, style: const TextStyle(fontSize: 13, color: K.muted)),
          ],
          const SizedBox(height: 12),
          child,
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final favs = _prefs.favoriteStores;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Text('Profili', style: display(26)),
          const SizedBox(height: 4),
          const Text('Pa llogari. Gjithçka ruhet në këtë telefon.', style: TextStyle(color: K.muted)),
          const SizedBox(height: 16),
          _section(
            'Masa ime',
            subtitle: 'Përdoret kur monitoron një produkt.',
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in const ['XS', 'S', 'M', 'L', 'XL', 'XXL'])
                ChoiceChip(
                  label: Text(s),
                  selected: _prefs.mySize == s,
                  onSelected: (sel) => _prefs.setSize(sel ? s : null),
                ),
            ]),
          ),
          _section(
            'Dyqanet e mia',
            subtitle: favs.isEmpty
                ? 'Po shfaqen të gjitha dyqanet. Zgjidh disa për t\'i parë vetëm ato.'
                : 'Kreu shfaq vetëm këto ${favs.length} dyqane.',
            child: _loading
                ? const LinearProgressIndicator()
                : (_stores.isEmpty
                    ? const Text('Nuk u ngarkuan dyqanet.', style: TextStyle(color: K.muted))
                    : Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final s in _stores)
                          FilterChip(
                            label: Text(s.name),
                            selected: favs.contains(s.slug),
                            onSelected: (_) => _prefs.toggleStore(s.slug),
                          ),
                      ])),
          ),
          _section(
            'Si funksionon',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const _Legend(color: K.green, bg: K.greenSoft, label: 'Reale',
                  text: 'Të paktën 10% nën çmimin e zakonshëm të 90 ditëve të fundit.'),
              const _Legend(color: K.orange, bg: K.orangeSoft, label: 'E rreme',
                  text: 'Dyqani e shfaq si zbritje, por çmimi nuk është më i ulët se zakonisht ose u ngrit pak para saj.'),
              const _Legend(color: K.blue, bg: K.blueSoft, label: 'Më i ulëti',
                  text: 'Çmimi më i ulët që kemi parë në periudhën e fundit.'),
              const SizedBox(height: 4),
              TextButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (ctx) => OnboardingScreen(onDone: () => Navigator.pop(ctx))),
                ),
                icon: const Icon(Icons.slideshow_outlined),
                label: const Text('Shiko prezantimin'),
              ),
            ]),
          ),
          _section(
            'Rreth aplikacionit',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text(
                'Kursim mbledh çmimet publike nga faqet zyrtare të dyqaneve. Nuk shet asgjë dhe nuk merr pagesa: '
                'blerja bëhet gjithmonë te dyqani. Nuk jemi të lidhur me asnjë nga dyqanet; emrat e tyre u përkasin '
                'pronarëve përkatës. Çmimet mund të ndryshojnë — çmimi në faqen e dyqanit është ai që vlen.',
                style: TextStyle(fontSize: 13, color: K.muted, height: 1.5),
              ),
              const SizedBox(height: 8),
              const Text(
                'Privatësia: nuk mbledhim emër, email apo vendndodhje. Serveri ruan vetëm një ID anonime të telefonit, '
                'produktet që monitoron dhe njoftimet e tua.',
                style: TextStyle(fontSize: 13, color: K.muted, height: 1.5),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Text('Versioni $appVersion', style: const TextStyle(fontSize: 12, color: K.muted)),
                const Spacer(),
                if (supportEmail.isNotEmpty)
                  TextButton(
                    onPressed: () => launchUrl(Uri.parse('mailto:$supportEmail?subject=Kursim'),
                        mode: LaunchMode.externalApplication),
                    child: const Text('Na shkruaj'),
                  ),
              ]),
            ]),
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final Color bg;
  final String label;
  final String text;
  const _Legend({required this.color, required this.bg, required this.label, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 78,
            padding: const EdgeInsets.symmetric(vertical: 3),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
            child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, height: 1.4))),
        ]),
      );
}
