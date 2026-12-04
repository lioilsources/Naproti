import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/soak_support.dart';
import 'package:table_api/table_api.dart';
import 'package:tg_blechy/tg_blechy.dart' show BlechyRules;
import 'package:tg_bowling/tg_bowling.dart' show BowlingTable;
import 'package:tg_cara/tg_cara.dart' show CaraTable;
import 'package:tg_clovece/tg_clovece.dart' show CloveceRules;
import 'package:tg_ctyri/tg_ctyri.dart';
import 'package:tg_dama/tg_dama.dart';
import 'package:tg_desetitisic/tg_desetitisic.dart' show DesetitisicTable;
import 'package:tg_domino/tg_domino.dart' show DominoRules;
import 'package:tg_halma/tg_halma.dart' show HalmaRules;
import 'package:tg_knofliky/tg_knofliky.dart' show KnoflikyRules;
import 'package:tg_kostky/tg_kostky.dart';
import 'package:tg_krabicka/tg_krabicka.dart' show KrabickaRules;
import 'package:tg_kulecnik/tg_kulecnik.dart' show KulecnikTable;
import 'package:tg_kulicky/tg_kulicky.dart' show KulickyTable;
import 'package:tg_kvarteto/tg_kvarteto.dart' show KvartetoRules;
import 'package:tg_machacek/tg_machacek.dart' show MachacekRules;
import 'package:tg_mankala/tg_mankala.dart' show MankalaRules;
import 'package:tg_minigolf/tg_minigolf.dart' show MinigolfTable;
import 'package:tg_mlyn/tg_mlyn.dart' show MlynTable;
import 'package:tg_ovecky/tg_ovecky.dart';
import 'package:tg_petanque/tg_petanque.dart' show PetanqueRules;
import 'package:tg_petr/tg_petr.dart' show PetrRules;
import 'package:tg_pexeso/tg_pexeso.dart';
import 'package:tg_piskvorky/tg_piskvorky.dart';
import 'package:tg_plechovky/tg_plechovky.dart' show PlechovkyRules;
import 'package:tg_prase/tg_prase.dart' show PraseTable;
import 'package:tg_prsi/tg_prsi.dart' show PrsiTable;
import 'package:tg_reversi/tg_reversi.dart';
import 'package:tg_sachy/tg_sachy.dart' show SachyRules;
import 'package:tg_sipky/tg_sipky.dart' show SipkyTable;
import 'package:tg_sirky/tg_sirky.dart';
import 'package:tg_sneci/tg_sneci.dart' show SneciRules;
import 'package:tg_soupana/tg_soupana.dart' show SoupanaRules;
import 'package:tg_tecky/tg_tecky.dart' show TeckyRules;
import 'package:tg_trefa/tg_trefa.dart' show TrefaRules;
import 'package:tg_vrhcaby/tg_vrhcaby.dart' show VrhcabyRules;
import 'package:tg_zajic/tg_zajic.dart' show ZajicRules;
import 'package:tg_zebriky/tg_zebriky.dart' show ZebrikyRules;

/// The turn-based rules of every playable game (plans/M2_DESKOVKY.md, M2-S15).
final List<TableRules<Object?, Object?, TableResult>> soaked = [
  DamaTable(),
  PexesoRules(),
  KostkyTable(),
  OveckyRules(),
  CtyriTable(),
  ReversiTable(),
  MlynTable(),
  PiskvorkyTable(),
  SirkyTable(),
  SachyRules(),
  VrhcabyRules(),
  CloveceRules(),
  MankalaRules(),
  ZajicRules(),
  HalmaRules(),
  TeckyRules(),
  ZebrikyRules(),
  PraseTable(),
  PrsiTable(),
  KvartetoRules(),
  DesetitisicTable(),
  TrefaRules(),
  SneciRules(),
  KrabickaRules(),
  PetrRules(),
  MachacekRules(),
  DominoRules(),
  KulickyTable(),
  CaraTable(),
  KulecnikTable(),
  SipkyTable(),
  MinigolfTable(),
  BowlingTable(),
  SoupanaRules(),
  BlechyRules(),
  KnoflikyRules(),
  PlechovkyRules(),
  PetanqueRules(),
].cast();

/// Seeds per config: `NAPROTI_SOAK_SEEDS` (the gate uses the default, `naproti soak` raises it).
final int seeds = int.tryParse(Platform.environment['NAPROTI_SOAK_SEEDS'] ?? '') ?? 5;

void main() {
  for (final rules in soaked) {
    test('soak ${rules.id}', () {
      expect(
        soakTable(
          rules,
          configs: vectorConfigs(rules.id, root: '..'),
          seeds: seeds,
        ),
        isEmpty,
      );
    }, timeout: const Timeout(Duration(minutes: 10)));
  }
}
