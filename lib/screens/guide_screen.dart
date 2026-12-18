import 'package:flutter/material.dart';

import '../store.dart';
import '../ui.dart';
import '../widgets/logo.dart';

/// Guia de primeiros passos (aparece na primeira abertura e em Ajustes).
class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key});

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuidePage {
  const _GuidePage(this.icon, this.title, this.text);
  final IconData? icon;
  final String title;
  final String text;
}

const _pages = [
  _GuidePage(
    null,
    'Bem-vindo ao Metro a Metro',
    'Planeje sua casa do primeiro metro à chave na mão: medidas, planta, '
        '3D, obra e gastos. Tudo fica no celular e funciona sem internet.',
  ),
  _GuidePage(
    Icons.grid_view,
    'Monte a planta',
    'Na aba Planta, toque em "+ Cômodo" ou, no menu ⋮, desenhe com o dedo. '
        'No modo mover (✥), arraste o cômodo para posicionar e puxe as '
        'paredes para mudar o tamanho. Elas grudam nas paredes vizinhas.',
  ),
  _GuidePage(
    Icons.upload_file,
    'Já tem a planta?',
    'Em Medir, toque em "Importar planta pronta" e escolha a foto ou o PDF. '
        'O app lê os nomes, as áreas e as cotas, acha as paredes de cada '
        'cômodo e mostra tudo colorido para você conferir. Dá para corrigir, '
        'desenhar o que faltou e arrastar os cantos. A planta fica pronta '
        'como base para as próximas reformas.',
  ),
  _GuidePage(
    Icons.view_in_ar,
    'Meça com a câmera',
    'Em Medir, "Escanear com a câmera (RA)": mire nos cantos do chão e o '
        'app cria o cômodo, com o pé-direito. Também dá para tocar nos '
        'cantos de uma foto 360°. Paredes tortas viram formato livre.',
  ),
  _GuidePage(
    Icons.pool,
    'Área de lazer',
    'No atalho Lazer, desenhe a piscina, a churrasqueira ou o jardim: o app '
        'calcula volume, revestimento, telhas, grama e terra, e manda para a '
        'lista de compras.',
  ),
  _GuidePage(
    Icons.checklist,
    'Tarefas e painel da obra',
    'Cadastre as tarefas de cada fase (fundação ao acabamento). A tela '
        'inicial mostra o progresso, o dinheiro previsto e gasto, e as '
        'próximas tarefas. Ao concluir uma tarefa, o app oferece lançar o '
        'gasto real.',
  ),
  _GuidePage(
    Icons.photo_camera_outlined,
    'Registre a obra',
    'Tire fotos antes de rebocar, marque canos e fios no raio-X da parede '
        'e lance os gastos para comparar com o previsto de cada fase.',
  ),
  _GuidePage(
    Icons.verified_user_outlined,
    'Seus dados ficam seguros',
    'Errou? Toque em desfazer (↶). O que você exclui vai para a lixeira '
        'por 30 dias, e o app guarda um ponto de restauração por dia. Para '
        'trocar de celular, use o backup completo em Exportar.',
  ),
  _GuidePage(
    Icons.dark_mode_outlined,
    'Claro ou escuro',
    'O botão de lua na tela inicial liga o tema escuro, mais confortável à '
        'noite. Em Ajustes dá para escolher seguir o tema do celular.',
  ),
];

class _GuideScreenState extends State<GuideScreen> {
  final _pc = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  void _finish() {
    StoreScope.read(context).setGuideSeen();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _pages.length - 1;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_page > 0) {
          _pc.previousPage(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut);
        } else {
          _finish();
        }
      },
      child: Scaffold(
        backgroundColor: kCard,
        body: SafeArea(
          child: Column(children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                  onPressed: _finish, child: const Text('Pular')),
            ),
            Expanded(
              child: PageView(
                controller: _pc,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  for (final pg in _pages)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (pg.icon == null)
                            const MetroLogo(size: 120)
                          else
                            CircleAvatar(
                              radius: 56,
                              backgroundColor: kGreenSoft,
                              child: Icon(pg.icon, size: 56, color: kGreen),
                            ),
                          const SizedBox(height: 32),
                          Text(pg.title,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700,
                                  color: kInk)),
                          const SizedBox(height: 16),
                          Text(pg.text,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 16, height: 1.45, color: kMuted)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < _pages.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.all(4),
                  width: i == _page ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i == _page ? kGreen : kLine,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ]),
            Padding(
              padding: const EdgeInsets.all(24),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: last
                      ? _finish
                      : () => _pc.nextPage(
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOut),
                  child: Text(last ? 'Começar' : 'Próximo'),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
