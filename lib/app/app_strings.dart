import 'package:flutter/widgets.dart';

/// Idiomas disponíveis no aplicativo.
enum AppLanguage {
  ptBr,
  en;

  Locale get locale =>
      this == AppLanguage.en ? const Locale('en') : const Locale('pt', 'BR');

  String get dateLocale => this == AppLanguage.en ? 'en' : 'pt_BR';

  String get label => this == AppLanguage.en ? 'English' : 'Português (BR)';
}

/// Textos da interface, com tradução em tempo de execução.
abstract final class AppStrings {
  static AppLanguage _language = AppLanguage.ptBr;

  static AppLanguage get language => _language;

  static bool get isEnglish => _language == AppLanguage.en;

  static void setLanguage(AppLanguage language) {
    _language = language;
  }

  static String _t(String pt, String en) =>
      _language == AppLanguage.en ? en : pt;

  static const appName = 'Stick2Planner';

  static String get agenda => _t('Agenda', 'Agenda');
  static String get inbox => _t('Caixinha', 'Inbox');
  static String get notes => _t('Notas', 'Notes');

  static String get agendaPlaceholderTitle =>
      _t('Agenda visual em construção', 'Visual calendar under construction');
  static String get agendaPlaceholderBody => _t(
    'A grade de dias, os post-its e os gestos de arrastar entram na próxima etapa. A data e as preferências já são persistidas.',
    'The day grid, post-its and drag gestures arrive in the next stage. The date and preferences are already persisted.',
  );

  static String get inboxPlaceholderBody => _t(
    'Crie um post-it na agenda ou aqui e use tags para organizar seus itens.',
    'Create a post-it in the calendar or here and use tags to organize your items.',
  );

  static String get notesEmptyMessage => _t(
    'Crie uma nota livre ou uma lista; depois selecione linhas para gerar post-its.',
    'Create a free note or a list, then select lines to create post-its.',
  );

  static String get today => _t('Hoje', 'Today');
  static String get selectedDay => _t('selecionado', 'selected');
  static String get selectedDate => _t('Data selecionada', 'Selected date');
  static String get postItsOnDay =>
      _t('Post-its no dia', 'Post-its on the day');
  static String get undated => _t('Sem data', 'Undated');
  static String get active => _t('Ativas', 'Active');
  static String get done => _t('Concluídas', 'Done');
  static String get cancelled => _t('Canceladas', 'Cancelled');
  static String get notesCount => _t('Notas', 'Notes');

  static String get newNote => _t('Nova nota', 'New note');
  static String get editNote => _t('Editar nota', 'Edit note');
  static String get noteTitle => _t('Título da nota', 'Note title');
  static String get noteTypeText => _t('Texto', 'Text');
  static String get noteTypeMarkdown =>
      _t('Texto · Markdown', 'Text · Markdown');
  static String get noteTypeChecklist => _t('Lista', 'List');
  static String get markdownLabel => _t('Markdown', 'Markdown');
  static String get markdownFieldHint => _t(
    '# Título\n\nEscreva livremente. Use **negrito**, *itálico*, listas, links e blocos de código.',
    '# Title\n\nWrite freely. Use **bold**, *italic*, lists, links and code blocks.',
  );
  static String get markdownHint => _t(
    'Markdown: # título, **negrito**, *itálico*, - item, 1. item, [link](url), `código`.',
    'Markdown: # heading, **bold**, *italic*, - item, 1. item, [link](url), `code`.',
  );
  static String get markdownToolsHeading1 => _t('Título 1', 'Heading 1');
  static String get markdownToolsHeading2 => _t('Título 2', 'Heading 2');
  static String get markdownToolsHeading3 => _t('Título 3', 'Heading 3');
  static String get markdownToolsBold => _t('Negrito', 'Bold');
  static String get markdownToolsItalic => _t('Itálico', 'Italic');
  static String get markdownToolsBulletList =>
      _t('Lista com marcadores', 'Bullet list');
  static String get markdownToolsNumberedList =>
      _t('Lista numerada', 'Numbered list');
  static String get markdownToolsLink => _t('Link', 'Link');
  static String get markdownToolsInlineCode =>
      _t('Código inline', 'Inline code');
  static String get markdownToolsCodeBlock =>
      _t('Bloco de código', 'Code block');
  static String get markdownToolsQuote => _t('Citação', 'Quote');
  static String get markdownToolsShowPreview =>
      _t('Mostrar prévia', 'Show preview');
  static String get markdownToolsHidePreview =>
      _t('Ocultar prévia', 'Hide preview');
  static String get markdownPreviewTitle => _t('Prévia', 'Preview');
  static String get markdownPreviewEmpty =>
      _t('Nada para pré-visualizar.', 'Nothing to preview.');
  static String get markdownLinkPlaceholder => _t('texto', 'text');
  static String get createPostItFromMarkdown =>
      _t('Criar post-it de trecho…', 'Create post-it from excerpt…');
  static String get snapshotSelectionHint => _t(
    'Selecione um trecho abaixo. Sem seleção, será usada a nota inteira.',
    'Select an excerpt below. Without a selection, the whole note is used.',
  );
  static String get selectWholeNote => _t('Nota inteira', 'Whole note');
  static String get noMarkdown =>
      _t('Nota sem conteúdo.', 'Note has no content.');
  static String get addLine => _t('Adicionar linha', 'Add line');
  static String get lineHint => _t('Escreva uma linha', 'Write a line');
  static String get noteTitleRequired =>
      _t('Informe um título para a nota.', 'Enter a note title.');
  static String get noteSaveError =>
      _t('Não foi possível salvar a nota.', 'Could not save the note.');
  static String get noteDeleteError =>
      _t('Não foi possível excluir a nota.', 'Could not delete the note.');
  static String get selectLinesHint => _t(
    'Mantenha pressionada uma linha para iniciar a seleção; depois toque nas outras.',
    'Press and hold a line to start selecting; then tap the others.',
  );
  static String get selectLinesHintDesktop => _t(
    'Ctrl+clique seleciona uma linha; Shift+clique seleciona um intervalo. Esc limpa.',
    'Ctrl+click selects a line; Shift+click selects a range. Esc clears.',
  );
  static String get copyMarkdown => _t('Copiar Markdown', 'Copy Markdown');
  static String get markdownCopied =>
      _t('Markdown copiado.', 'Markdown copied.');
  static String get createPostItFromSelection =>
      _t('Criar post-it do trecho', 'Create post-it from excerpt');
  static String get clearSelection => _t('Limpar seleção', 'Clear selection');
  static String get noteLinkedPostIts =>
      _t('Post-its vinculados', 'Linked post-its');
  static String get createTaskFromNote =>
      _t('Criar tarefa com esta nota', 'Create task with this note');
  static String get linkToPostIt =>
      _t('Vincular a post-it…', 'Link to post-it…');
  static String get linkNote => _t('Vincular nota…', 'Link note…');
  static String get unlinkNote => _t('Desvincular nota', 'Unlink note');
  static String get openNote => _t('Abrir nota', 'Open note');
  static String get openInAgenda => _t('Abrir na Agenda', 'Open in Calendar');
  static String get postItNotFound =>
      _t('Post-it não encontrado.', 'Post-it not found.');
  static String get postItWithoutDate =>
      _t('Este post-it não tem data definida.', 'This post-it has no date.');
  static String get showPostItDetails => _t('Ver detalhes', 'View details');
  static String get openDay => _t('Abrir dia', 'Open day');
  static String get newTask => _t('Nova tarefa', 'New task');
  static String get newEvent => _t('Novo evento', 'New event');
  static String get noteSnapshots =>
      _t('Trechos desta nota', 'Excerpts from this note');
  static String get selectNote => _t('Selecionar nota', 'Select note');
  static String get selectPostIt => _t('Selecionar post-it', 'Select post-it');
  static String get noteDeleted => _t('Nota excluída.', 'Note deleted.');
  static String get deleteNote => _t('Excluir nota', 'Delete note');
  static String get deleteNoteQuestion => _t('Excluir nota?', 'Delete note?');
  static String get deleteNoteExplanation => _t(
    'A nota sairá do caderno, mas o registro será preservado no banco.',
    'The note leaves the notebook, but the record is preserved in the database.',
  );
  static String get deleteNoteLinkedWarning => _t(
    'Esta nota está vinculada a post-its. Os vínculos serão removidos; trechos já copiados são preservados.',
    'This note is linked to post-its. Links will be removed; copied excerpts are preserved.',
  );
  static String get noteSnapshotHint => _t(
    'Snapshot: editar a nota não altera este texto.',
    'Snapshot: editing the note does not change this text.',
  );
  static String get noteLiveLink => _t(
    'Nota vinculada: o conteúdo acompanha as edições da nota.',
    'Linked note: content follows note edits.',
  );
  static String get linkedNoteChip => _t('Nota vinculada', 'Linked note');
  static String get noteExcerptChip => _t('Trecho copiado', 'Copied excerpt');
  static String get noNotes => _t('Nenhuma nota ainda.', 'No notes yet.');
  static String get noLines => _t('Nenhuma linha.', 'No lines.');
  static String get selectPostItEmpty =>
      _t('Nenhum post-it disponível.', 'No post-it available.');
  static String get linkNoteError =>
      _t('Não foi possível vincular a nota.', 'Could not link the note.');
  static String get createPostItError =>
      _t('Não foi possível criar o post-it.', 'Could not create the post-it.');
  static String get noteLines => _t('linhas', 'lines');

  static String noteCount(int count) => _language == AppLanguage.en
      ? '$count ${count == 1 ? 'note' : 'notes'}'
      : '$count ${count == 1 ? 'nota' : 'notas'}';

  static String linkedPostItsCount(int count) => _language == AppLanguage.en
      ? '$count ${count == 1 ? 'post-it' : 'post-its'}'
      : '$count ${count == 1 ? 'post-it' : 'post-its'}';

  static String selectedLines(int count) =>
      _language == AppLanguage.en ? '$count selected' : '$count selecionada(s)';

  static String get loading =>
      _t('Carregando dados locais…', 'Loading local data…');
  static String get loadError => _t(
    'Não foi possível carregar os dados locais.',
    'Could not load local data.',
  );
  static String get emptyInbox =>
      _t('Nada na caixinha ainda.', 'Inbox is empty.');
  static String get emptyNotes =>
      _t('Nenhuma nota criada ainda.', 'No notes created yet.');
  static String get allFilter => _t('Todas', 'All');
  static String get itemsCount => _t('itens', 'items');
  static String get inboxFilterHighlights => _t('Feitos', 'Feats');
  static String get inboxFilterRecurring => _t('Recorrentes', 'Recurring');
  static String get inboxFilterClear => _t('Limpar filtros', 'Clear filters');
  static String get inboxFilterNoMatches =>
      _t('Nenhum item com esses filtros.', 'No items match these filters.');
  static String get inboxFilterNoMatchesBody => _t(
    'Limpe os filtros ou escolha outra combinação.',
    'Clear the filters or choose another combination.',
  );
  static String get recurringLabel => _t('Recorrente', 'Recurring');
  static String get searchHint =>
      _t('Buscar por título, detalhe ou nota', 'Search title, details or note');
  static String get sortBy => _t('Ordenar', 'Sort');
  static String get sortDate => _t('Data', 'Date');
  static String get sortUpdated => _t('Atualização', 'Updated');
  static String get sortTitle => _t('Título', 'Title');
  static String get noResults =>
      _t('Nenhum post-it encontrado.', 'No post-it found.');
  static String get noResultsBody => _t(
    'Tente outro título, detalhe ou nota.',
    'Try another title, detail or note.',
  );
  static String get editInInbox => _t('Editar', 'Edit');
  static String get statusMenu => _t('Ações de estado', 'Status actions');

  static String get nextStage => _t('Próxima etapa', 'Next stage');

  static String get settings => _t('Configurações', 'Settings');
  static String get settingsAppearance =>
      _t('Aparência e idioma', 'Appearance and language');
  static String get settingsTheme => _t('Tema do aplicativo', 'App theme');
  static String get settingsThemeSystem => _t('Sistema', 'System');
  static String get settingsThemeLight => _t('Claro', 'Light');
  static String get settingsThemeDark => _t('Escuro', 'Dark');
  static String get settingsPalette =>
      _t('Cor de destaque e fundo', 'Accent and background color');
  static String get paletteEmerald => _t('Verde', 'Emerald');
  static String get paletteOcean => _t('Oceano', 'Ocean');
  static String get paletteSunset => _t('Pôr do sol', 'Sunset');
  static String get paletteLavender => _t('Lavanda', 'Lavender');
  static String get paletteRose => _t('Rosa', 'Rose');
  static String get paletteGraphite => _t('Grafite', 'Graphite');
  static String get settingsPaletteHelp => _t(
    'Gradiente de fundo e cor de destaque do aplicativo.',
    'App background gradient and accent color.',
  );
  static String get settingsAnimations =>
      _t('Animações e transições', 'Animations and transitions');
  static String get settingsAnimationsHelp => _t(
    'Ativa transições, folhear de páginas e efeitos de toque.',
    'Enables transitions, page turning and touch effects.',
  );
  static String get settingsKeepAwake =>
      _t('Manter tela ligada durante o uso', 'Keep screen on while in use');
  static String get settingsKeepAwakeHelp => _t(
    'Evita que a tela desligue enquanto o planner estiver aberto.',
    'Prevents the screen from sleeping while the planner is open.',
  );
  static String get settingsAgendaBehavior =>
      _t('Comportamento da agenda', 'Calendar behavior');
  static String get settingsTags => _t('Tags', 'Tags');
  static String get settingsTagsHelp => _t(
    'Criar, editar e excluir tags compartilhadas.',
    'Create, edit and delete shared tags.',
  );
  static String get tagsTitle => _t('Tags', 'Tags');
  static String get tagsEmpty => _t(
    'Nenhuma tag criada ainda. Crie uma para identificar eventos e tarefas.',
    'No tags yet. Create one to label events and tasks.',
  );
  static String get tagNew => _t('Nova tag', 'New tag');
  static String get tagEdit => _t('Editar tag', 'Edit tag');
  static String get tagName => _t('Nome da tag', 'Tag name');
  static String get tagNameEmpty => _t('Informe um nome.', 'Enter a name.');
  static String get tagNameDuplicate => _t(
    'Já existe uma tag com esse nome.',
    'A tag with this name already exists.',
  );
  static String get tagNameLong =>
      _t('Use no máximo 40 caracteres.', 'Use at most 40 characters.');
  static String get tagColor => _t('Cor', 'Color');
  static String get tagTonePrimary => _t('Destaque', 'Accent');
  static String get tagToneSecondary => _t('Secundária', 'Secondary');
  static String get tagToneTertiary => _t('Terciária', 'Tertiary');
  static String get tagTonePrimarySoft => _t('Destaque suave', 'Soft accent');
  static String get tagToneSecondarySoft =>
      _t('Secundária suave', 'Soft secondary');
  static String get tagDeleteTitle => _t('Excluir tag?', 'Delete tag?');
  static String get tagDeleteBody => _t(
    'A tag será removida dos eventos e tarefas, mas os itens não serão excluídos.',
    'The tag will be removed from events and tasks, but the items are kept.',
  );
  static String get tagFilter => _t('Filtrar por tags', 'Filter by tags');
  static String get tagFilterClear => _t('Limpar tags', 'Clear tags');
  static String get tagFilterEmpty => _t(
    'Nenhuma tag criada ainda. Crie uma para filtrar a Caixinha.',
    'No tags yet. Create one to filter the Inbox.',
  );
  static String get tagFilterNoMatches =>
      _t('Nenhum item com essas tags.', 'No items with these tags.');
  static String get tagFilterNoMatchesBody => _t(
    'Limpe o filtro ou selecione outras tags para ver mais itens.',
    'Clear the filter or select other tags to see more items.',
  );
  static String get tagSelectTitle => _t('Selecionar tags', 'Select tags');
  static String get tagSelectHelp => _t(
    'Toque para associar ou remover tags deste item.',
    'Tap to add or remove tags from this item.',
  );
  static String get tagCreateFirst => _t(
    'Crie uma tag antes de associar.',
    'Create a tag before assigning one.',
  );
  static String get tagNone => _t('Sem tags', 'No tags');
  static String get tagManage => _t('Gerenciar tags', 'Manage tags');
  static String get tagDeleted => _t('Tag excluída.', 'Tag deleted.');
  static String get tagSaved => _t('Tag salva.', 'Tag saved.');
  static String get eventTime => _t('Horário', 'Time');
  static String get eventTimeAdd => _t('Adicionar horário', 'Add time');
  static String get eventTimeClear => _t('Remover horário', 'Remove time');
  static String get timeConflictTitle =>
      _t('Conflito de horário', 'Time conflict');
  static String get timeConflictBadge =>
      _t('Conflito de horário', 'Time conflict');
  static String get timeConflictWarning => _t(
    'Já existe um post-it neste horário:',
    'A post-it already exists at this time:',
  );
  static String get timeConflictSaveHelp =>
      _t('Salvar mesmo assim?', 'Save anyway?');
  static String get timeConflictSave => _t('Salvar mesmo assim', 'Save anyway');
  static String get eventTimeHelp => _t(
    'Opcional, exibido no post-it do evento.',
    'Optional, shown on the event post-it.',
  );
  static String get settingsHints => _t('Mostrar dicas', 'Show hints');
  static String get settingsHintsHelp => _t(
    'Mostra dicas contextuais em todas as telas: agenda, notas e rotinas.',
    'Shows contextual hints across the app: calendar, notes and routines.',
  );
  static String get settingsHintsHelpDesktop => _t(
    'Mostra dicas de mouse/teclado em todas as telas e a contagem de post-its sem data.',
    'Shows mouse/keyboard hints across the app and the undated post-it count.',
  );
  static String get settingsDesktopShortcuts =>
      _t('Atalhos do desktop', 'Desktop shortcuts');
  static String get settingsDesktopShortcutsHelp => _t(
    'Comandos de teclado e mouse para criar, editar e navegar.',
    'Keyboard and mouse commands for creating, editing and navigating.',
  );
  static String get settingsSync =>
      _t('Conexão e sincronização', 'Connection and sync');
  static String get syncConnection =>
      _t('Endereço e teste de conexão', 'Server address and connection test');
  static String get syncPaired => _t('Pareado', 'Paired');
  static String get syncDeviceFallback => _t('dispositivo', 'device');
  static String get syncNotPaired => _t('Não pareado', 'Not paired');
  static String get syncPairFirst =>
      _t('Pareie o dispositivo primeiro', 'Pair the device first');
  static String get syncReviewTitle =>
      _t('Revisar sincronização', 'Review sync');
  static String get syncReviewHelp => _t(
    'Os dados deste aparelho e do servidor são diferentes. Escolha qual conjunto deve ser mantido antes de continuar.',
    'Data on this device and on the server differ. Choose which set to keep before continuing.',
  );
  static String get syncLocalData => _t('Este aparelho', 'This device');
  static String get syncRemoteData => _t('Servidor', 'Server');
  static String get syncCountPostIts => _t('Post-its', 'Post-its');
  static String get syncCountNotes => _t('Notas', 'Notes');
  static String get syncCountEvents => _t('Eventos', 'Events');
  static String get syncCountTasks => _t('Tarefas', 'Tasks');
  static String get syncCountTags => _t('Tags', 'Tags');
  static String get syncCountRoutines => _t('Rotinas', 'Routines');
  static String get syncCountHistory => _t('Histórico', 'History');
  static String get syncKeepLocal => _t('Manter local', 'Keep local');
  static String get syncKeepRemote => _t('Manter remoto', 'Keep remote');
  static String get syncKeepLocalHelp => _t(
    'Envia notas, post-its e eventos deste aparelho e remove do servidor os que não existem aqui. O histórico é preservado.',
    'Sends notes, post-its and events from this device and removes from the server those that do not exist here. History is preserved.',
  );
  static String get syncKeepRemoteHelp => _t(
    'Substitui os dados deste aparelho pelos dados do servidor. Alterações pendentes não sincronizadas são descartadas; exclusões já confirmadas continuam pendentes.',
    'Replaces this device data with the server data. Unsent pending edits are discarded; confirmed deletions remain pending.',
  );
  static String get syncKeepRemotePendingWarning => _t(
    'Há alterações pendentes neste aparelho que não serão enviadas.',
    'There are pending changes on this device that will not be sent.',
  );
  static String get syncKeepRemoteConfirmTitle =>
      _t('Substituir dados locais?', 'Replace local data?');
  static String syncKeepRemoteConfirmBody(int pending) => _t(
    'Esta operação descarta $pending alteração(ões) pendente(s) deste aparelho. Exclusões confirmadas são mantidas e continuarão pendentes até o servidor confirmar. Deseja continuar?',
    'This operation discards $pending pending change(s) on this device. Confirmed deletions are kept and remain pending until the server acknowledges them. Continue?',
  );
  static String get syncPendingReview =>
      _t('Revisão necessária', 'Review required');
  static String get syncReviewAction => _t('Revisar agora', 'Review now');
  static String get syncServerUrl =>
      _t('Endereço do servidor', 'Server address');
  static String get syncServerUrlHint =>
      _t('http://192.168.0.10:8090', 'http://192.168.0.10:8090');
  static String get syncSaveUrl => _t('Salvar endereço', 'Save address');
  static String get syncUrlSaved => _t('Endereço salvo.', 'Address saved.');
  static String get syncUrlInvalid => _t(
    'Endereço inválido. Use http:// ou https://.',
    'Invalid address. Use http:// or https://.',
  );
  static String get syncTest => _t('Testar conexão', 'Test connection');
  static String syncTestOk(String serverId) => _language == AppLanguage.en
      ? 'Server reachable ($serverId).'
      : 'Servidor acessível ($serverId).';
  static String get syncTestFailed => _t(
    'Não foi possível alcançar o servidor.',
    'Could not reach the server.',
  );
  static String get syncEnabled =>
      _t('Sincronização automática', 'Automatic sync');
  static String get syncNow => _t('Sincronizar agora', 'Sync now');
  static String get syncRunning => _t('Sincronizando…', 'Syncing…');
  static String syncDone(int pushed, int pulled, int copies) =>
      _language == AppLanguage.en
      ? 'Sync done: $pushed sent, $pulled received, $copies conflict copies.'
      : 'Sync concluído: $pushed enviados, $pulled recebidos, $copies cópias de conflito.';
  static String syncPending(int count) =>
      _language == AppLanguage.en ? '$count pending' : '$count pendentes';
  static String syncLastSync(String date) =>
      _language == AppLanguage.en ? 'Last sync: $date' : 'Último sync: $date';
  static String syncLastSyncLabel(DateTime? value) {
    if (value == null) return syncNever;
    final local = value.toLocal();
    final date =
        '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
    return syncLastSync(date);
  }

  static String get syncNever => _t('Nunca sincronizado.', 'Never synced.');
  static String get syncNotConfigured => _t(
    'Configure o endereço e pareie o dispositivo.',
    'Set the address and pair this device.',
  );
  static String get syncError => _t(
    'Falha na sincronização. Verifique servidor e rede.',
    'Sync failed. Check server and network.',
  );
  static String get syncPair =>
      _t('Parear este dispositivo', 'Pair this device');
  static String get syncPairTitle => _t('Pareamento', 'Pairing');
  static String get syncPairHelp => _t(
    'Cole o JSON/código gerado no servidor ou escaneie o QR.',
    'Paste the JSON/code from the server or scan the QR.',
  );
  static String get syncPairCodeHint =>
      _t('Código de pareamento', 'Pairing code');
  static String get syncPairSuccess =>
      _t('Dispositivo pareado.', 'Device paired.');
  static String get syncPairFailed =>
      _t('Pareamento recusado ou expirado.', 'Pairing refused or expired.');
  static String get syncScanQr => _t('Escanear QR', 'Scan QR');
  static String get syncScanHint =>
      _t('Aponte para o QR de pareamento', 'Point at the pairing QR');
  static String get syncScannerError => _t(
    'Câmera indisponível. Use o código manual.',
    'Camera unavailable. Use the manual code.',
  );
  static String get syncScanUnavailable => _t(
    'A leitura de QR pela câmera está disponível no aplicativo Android. Cole o código de pareamento manualmente.',
    'Camera QR scanning is available in the Android app. Paste the pairing code manually.',
  );
  static String get syncDisconnect =>
      _t('Desconectar deste servidor', 'Disconnect from this server');
  static String get syncDisconnectConfirm => _t(
    'Remover servidor e token deste dispositivo?',
    'Remove server and token from this device?',
  );
  static String get syncDisconnected =>
      _t('Servidor desconectado.', 'Server disconnected.');
  static String get syncErrorDetail => _t('Detalhes', 'Details');

  static String get settingsAbout => _t('Sobre o aplicativo', 'About the app');
  static String get settingsAboutHelp =>
      _t('Versão, descrição e links', 'Version, description and links');
  static String get aboutTitle =>
      _t('Sobre o Stick2Planner', 'About Stick2Planner');
  static String get aboutDescription => _t(
    'Planner visual offline-first para Android, Windows e Linux. Agenda, Caixinha e notas Markdown ficam no aparelho; a sincronização entre dispositivos é opcional e usa um servidor próprio.',
    'Offline-first visual planner for Android, Windows and Linux. Calendar, inbox and Markdown notes stay on the device; syncing between devices is optional and uses your own server.',
  );
  static String aboutVersion(String version) =>
      _language == AppLanguage.en ? 'Version $version' : 'Versão $version';
  static String get aboutRepository =>
      _t('Repositório no GitHub', 'GitHub repository');
  static String get aboutProfile =>
      _t('MikeMequis1 no GitHub', 'MikeMequis1 on GitHub');
  static String get aboutLinkFailed =>
      _t('Não foi possível abrir o link.', 'Could not open the link.');
  static String get keyboardShortcutsTitle =>
      _t('Atalhos de teclado', 'Keyboard shortcuts');
  static String get keyboardShortcutsHelp => _t(
    'Atalhos disponíveis na janela principal do desktop.',
    'Shortcuts available in the desktop main window.',
  );
  static String get shortcutSections => _t(
    'Ir para Agenda, Caixinha, Notas ou Rotinas',
    'Go to Agenda, Inbox, Notes or Routines',
  );
  static String get shortcutNewItem =>
      _t('Criar item na seção atual', 'Create an item in the current section');
  static String get shortcutSettings =>
      _t('Abrir Configurações', 'Open Settings');
  static String get shortcutSync => _t('Abrir Sincronização', 'Open Sync');
  static String get shortcutPreviousPeriod =>
      _t('Período anterior', 'Previous period');
  static String get shortcutNextPeriod => _t('Próximo período', 'Next period');
  static String get shortcutToday => _t('Ir para hoje', 'Go to today');
  static String get shortcutHelp =>
      _t('Mostrar esta lista de atalhos', 'Show this shortcut list');
  static String get shortcutNextSection =>
      _t('Próxima seção / seção anterior', 'Next section / previous section');
  static String get shortcutDayNavigation =>
      _t('Dia anterior / próximo dia', 'Previous day / next day');
  static String get shortcutMode =>
      _t('Aumentar / reduzir dias visíveis', 'Increase / reduce visible days');
  static String get shortcutSave =>
      _t('Salvar no editor ou diálogo', 'Save in the editor or dialog');
  static String get shortcutMarkdown => _t(
    'Negrito / itálico / link no Markdown',
    'Bold / italic / link in Markdown',
  );
  static String get shortcutContextMenu =>
      _t('Abrir menu de contexto do item', 'Open the item context menu');
  static String get shortcutLineSelection => _t(
    'Selecionar linha / intervalo de linhas',
    'Select a line / a range of lines',
  );
  static String get shortcutDelete => _t(
    'Excluir item selecionado (com confirmação)',
    'Delete selected item (with confirmation)',
  );
  static String get shortcutGroupGlobal => _t('Global', 'Global');
  static String get shortcutGroupAgenda => _t('Agenda', 'Agenda');
  static String get shortcutGroupInbox => _t('Caixinha', 'Inbox');
  static String get shortcutGroupNotes => _t('Notas', 'Notes');
  static String get shortcutGroupRoutines => _t('Rotinas', 'Routines');
  static String get shortcutGroupEditors =>
      _t('Editores e diálogos', 'Editors and dialogs');
  static String get shortcutSelectionHelp => _t(
    'Teclas únicas exigem foco na seção e seleção visível. Campos de texto e editores não são interceptados.',
    'Single keys require section focus and a visible selection. Text fields and editors are not intercepted.',
  );
  static String get shortcutListNavigation =>
      _t('↑ ↓ · Navegar entre itens', '↑ ↓ · Move between items');
  static String get shortcutOpenItem => _t('Enter · Abrir', 'Enter · Open');
  static String get shortcutEditItem => _t('E · Editar', 'E · Edit');
  static String get shortcutToggleItem =>
      _t('Space · Concluir / reabrir', 'Space · Complete / reopen');
  static String get shortcutDeleteItem => _t(
    'Delete · Excluir com confirmação',
    'Delete · Delete with confirmation',
  );
  static String get shortcutClearSelection =>
      _t('Esc · Limpar seleção', 'Esc · Clear selection');
  static String get shortcutAgendaItemNavigation =>
      _t('↑ ↓ · Selecionar item do dia', '↑ ↓ · Select an item in the day');
  static String get shortcutAgendaDayNavigation =>
      _t('← → · Dia anterior / seguinte', '← → · Previous / next day');
  static String get shortcutAgendaMonthNavigation => _t(
    'No mês, ↑ ↓ · Semana anterior / seguinte',
    'In month view, ↑ ↓ · Previous / next week',
  );
  static String get shortcutExpandRoutine => _t(
    'Enter · Expandir / recolher rotina',
    'Enter · Expand / collapse routine',
  );
  static String get shortcutDeleteActivity => _t(
    'Delete · Excluir atividade selecionada',
    'Delete · Delete selected activity',
  );
  static String get shortcutRoutineProgress =>
      _t('P · Ver progresso das rotinas', 'P · View routine progress');
  static String get shortcutNewTask => _t(
    'N · Nova tarefa no dia selecionado',
    'N · New task on the selected day',
  );
  static String get shortcutNewEvent => _t(
    'Shift + N · Novo evento no dia selecionado',
    'Shift + N · New event on the selected day',
  );
  static String get shortcutNewNote => _t('N · Nova nota', 'N · New note');
  static String get shortcutNewRoutine =>
      _t('N · Nova rotina', 'N · New routine');
  static String get shortcutMenuKey => _t(
    'Shift + F10 ou tecla Menu · Menu de contexto',
    'Shift + F10 or Menu key · Context menu',
  );
  static String get shortcutNotePreview => _t(
    'Ctrl + Shift + P · Alternar visualização Markdown',
    'Ctrl + Shift + P · Toggle Markdown preview',
  );
  static String get keyboardHintInbox => _t(
    '↑↓ selecionar · Enter abrir · E editar · Space concluir · Delete excluir · Esc limpar',
    '↑↓ select · Enter open · E edit · Space complete · Delete delete · Esc clear',
  );
  static String get keyboardHintNotes => _t(
    '↑↓ selecionar · Enter abrir · E editar · N nova · Delete excluir · Esc limpar',
    '↑↓ select · Enter open · E edit · N new · Delete delete · Esc clear',
  );
  static String get keyboardHintRoutines => _t(
    '←→ dia · ↑↓ selecionar · Enter expandir · E editar · P progresso · Space concluir atividade · Delete excluir · Esc limpar',
    '←→ day · ↑↓ select · Enter expand · E edit · P progress · Space complete activity · Delete delete · Esc clear',
  );
  static String get keyboardHintAgenda => _t(
    '←→ dia · ↑↓ item · Enter abrir · E editar · N tarefa · Shift+N evento · Esc limpar',
    '←→ day · ↑↓ item · Enter open · E edit · N task · Shift+N event · Esc clear',
  );
  static String get settingsLanguage =>
      _t('Idioma da interface', 'Interface language');
  static String get settingsLanguageHelp =>
      _t('Idioma da interface e das datas.', 'Interface and date language.');
  static String get settingsBackup =>
      _t('Backup e restauração', 'Backup and restore');
  static String get settingsBackupHelp => _t(
    'Exporte todos os dados em um arquivo JSON ou restaure um backup. A importação substitui os dados atuais.',
    'Export all data to a JSON file or restore a backup. Importing replaces current data.',
  );
  static String get backupExport =>
      _t('Exportar dados (JSON)', 'Export data (JSON)');
  static String get backupImport =>
      _t('Importar dados (JSON)', 'Import data (JSON)');
  static String backupExportSuccess(String path) => _language == AppLanguage.en
      ? 'Backup exported: $path'
      : 'Backup exportado: $path';
  static String get backupExportCanceled =>
      _t('Exportação cancelada.', 'Export cancelled.');
  static String get backupImportCanceled =>
      _t('Importação cancelada.', 'Import cancelled.');
  static String get backupImportConfirmTitle =>
      _t('Substituir todos os dados?', 'Replace all data?');
  static String backupImportCounts(int postIts, int notes) =>
      _language == AppLanguage.en
      ? '$postIts post-its and $notes notes will be restored.'
      : '$postIts post-its e $notes notas serão restaurados.';
  static String backupImportDate(String date) =>
      _language == AppLanguage.en ? 'Backup from $date.' : 'Backup de $date.';
  static String get backupImportWarning => _t(
    'Os dados atuais serão substituídos. Um snapshot automático será criado antes da importação.',
    'Current data will be replaced. An automatic snapshot is created before importing.',
  );
  static String backupImported(int postIts, int notes) =>
      _language == AppLanguage.en
      ? 'Backup restored: $postIts post-its and $notes notes.'
      : 'Backup restaurado: $postIts post-its e $notes notas.';
  static String backupSnapshotCreated(String path) =>
      _language == AppLanguage.en ? 'Snapshot: $path' : 'Snapshot: $path';
  static String backupImportedTombstones(int total, int fromBackup) =>
      _language == AppLanguage.en
      ? '$total pending deletion(s) to sync ($fromBackup from the backup).'
      : '$total exclusão(ões) pendente(s) para sincronizar ($fromBackup do backup).';
  static String backupIncludedTombstones(int count) =>
      _language == AppLanguage.en
      ? '$count pending deletion(s) included in the backup.'
      : '$count exclusão(ões) pendente(s) incluída(s) no backup.';
  static String backupPendingChangesWarning(int count) =>
      _language == AppLanguage.en
      ? '$count pending sync change(s) will be discarded. Confirmed deletions are preserved.'
      : '$count alteração(ões) de sync pendente(s) serão descartadas. Exclusões confirmadas são preservadas.';
  static String get backupErrorInvalid =>
      _t('Arquivo de backup inválido.', 'Invalid backup file.');
  static String get backupErrorChecksum => _t(
    'O conteúdo do arquivo não confere com o checksum.',
    'File contents do not match the checksum.',
  );
  static String get backupErrorVersion => _t(
    'Versão de backup incompatível com este aplicativo.',
    'Backup version is not supported by this app.',
  );
  static String get backupErrorSchema => _t(
    'O backup usa um esquema de dados incompatível.',
    'The backup uses an unsupported data schema.',
  );
  static String get backupErrorGeneric => _t(
    'Não foi possível concluir a operação de backup.',
    'Could not complete the backup operation.',
  );
  static String get backupSnapshots =>
      _t('Snapshots automáticos', 'Automatic snapshots');
  static String get backupSnapshotsEmpty =>
      _t('Nenhum snapshot ainda.', 'No snapshots yet.');
  static String get backupRestoreSnapshot =>
      _t('Restaurar snapshot', 'Restore snapshot');
  static String get backupRestoreConfirmTitle =>
      _t('Restaurar este snapshot?', 'Restore this snapshot?');
  static String backupRestoreConfirmBody(String date) =>
      _language == AppLanguage.en
      ? 'Current data will be replaced by the snapshot from $date. A new snapshot is created first.'
      : 'Os dados atuais serão substituídos pelo snapshot de $date. Um novo snapshot será criado antes.';
  static String get confirm => _t('Confirmar', 'Confirm');

  static String get viewModeDay => _t('Dia', 'Day');
  static String get viewModeFourDays => _t('4 dias', '4 days');
  static String get viewModeWeek => _t('Semana', 'Week');
  static String get viewModeTwoWeeks => _t('2 semanas', '2 weeks');
  static String get viewModeMonth => _t('Mês', 'Month');
  static String get recurringShort => _t('Pendência', 'Pending');
  static String get eventRepeat => _t('Repetir evento', 'Repeat event');
  static String get repeatNone => _t('Não repetir', 'Does not repeat');
  static String get repeatDaily => _t('Diário', 'Daily');
  static String get repeatWeekly => _t('Semanal', 'Weekly');
  static String get repeatMonthly => _t('Mensal', 'Monthly');
  static String get repeatYearly => _t('Anual', 'Yearly');
  static String get recurrenceEnd => _t('Repetir até', 'Repeat until');
  static String get recurrenceEndClear => _t('Sem data final', 'No end date');
  static String recurrenceUntil(String date) =>
      _language == AppLanguage.en ? 'until $date' : 'até $date';
  static String get occurrenceScopeTitle =>
      _t('Aplicar a quais ocorrências?', 'Apply to which occurrences?');
  static String get occurrenceScopeThisDay =>
      _t('Somente este dia', 'This day only');
  static String get occurrenceScopeSeries =>
      _t('Evento inteiro', 'Entire event');
  static String get repeatEveryWeeks =>
      _t('A cada quantas semanas', 'Every how many weeks');
  static String get repeatEveryMonths =>
      _t('A cada quantos meses', 'Every how many months');
  static String get repeatSummaryDaily =>
      _t('Repete diariamente', 'Repeats daily');
  static String repeatSummaryWeekly(int count) => count == 1
      ? _t('Repete toda semana', 'Repeats every week')
      : _t('Repete a cada $count semanas', 'Repeats every $count weeks');
  static String repeatSummaryMonthly(int count) => count == 1
      ? _t('Repete todo mês', 'Repeats every month')
      : _t('Repete a cada $count meses', 'Repeats every $count months');
  static String get splitSeriesTitle =>
      _t('Mover ocorrência recorrente?', 'Move recurring occurrence?');
  static String get splitSeriesBody => _t(
    'As ocorrências anteriores serão mantidas e a recorrência será atualizada '
        'a partir da ocorrência selecionada.',
    'Previous occurrences will be kept and the recurrence will be updated '
        'from the selected occurrence.',
  );
  static String get splitSeriesConfirm =>
      _t('Mover e atualizar', 'Move and update');
  static String get splitSeriesInvalidTarget => _t(
    'Escolha uma data posterior ao início desta ocorrência.',
    'Choose a date after the start of this occurrence.',
  );
  static String get routineReminderTitle =>
      _t('Lembrete de rotina', 'Routine reminder');
  static String routineReminderBody(String target, int index, int total) =>
      _t('$target · $index de $total', '$target · $index of $total');
  static String get routineReminderDone => _t('Concluir', 'Complete');
  static String get reminders => _t('Lembretes', 'Reminders');
  static String get addReminder => _t('Novo lembrete', 'New reminder');
  static String get noReminders =>
      _t('Nenhum lembrete configurado.', 'No reminders configured.');
  static String get reminderTarget => _t('Atividade', 'Activity');
  static String get reminderWholeRoutine =>
      _t('Rotina inteira', 'Whole routine');
  static String get reminderMode => _t('Modalidade', 'Mode');
  static String get reminderByFrequency =>
      _t('Frequência diária', 'Daily frequency');
  static String get reminderByTimes =>
      _t('Horários definidos', 'Specific times');
  static String get reminderTimesPerDay => _t('Vezes por dia', 'Times per day');
  static String get reminderPeriodStart =>
      _t('Início do período', 'Period start');
  static String get reminderPeriodEnd => _t('Fim do período', 'Period end');
  static String get reminderTimes => _t('Horários', 'Times');
  static String get reminderAddTime => _t('Adicionar horário', 'Add time');
  static String get reminderDays => _t('Dias da semana', 'Weekdays');
  static String get reminderEnabled => _t('Ativo', 'Enabled');
  static String get reminderPaused => _t('Pausado', 'Paused');
  static String get reminderInvalid => _t(
    'Informe pelo menos um horário válido e um período correto.',
    'Enter at least one valid time and a valid period.',
  );
  static String get reminderDelete =>
      _t('Excluir lembrete?', 'Delete reminder?');
  static String get saveReminders => _t('Salvar lembretes', 'Save reminders');
  static String get dashboard =>
      _t('Progresso das rotinas', 'Routine progress');
  static String get dashboardActivity =>
      _t('Rotina ou atividade', 'Routine or activity');
  static String get dashboardAllActivities =>
      _t('Todas as atividades', 'All activities');
  static String get dashboardExecutions => _t('Execuções', 'Executions');
  static String get dashboardActiveDays => _t('Dias ativos', 'Active days');
  static String get dashboardStreak => _t('Sequência', 'Streak');
  static String get dashboardAverage =>
      _t('Média por dia ativo', 'Average per active day');
  static String get dashboardEvolution => _t('Evolução', 'Evolution');
  static String get dashboardByPeriod => _t('Por período', 'By period');
  static String get dashboardHeatmap =>
      _t('Frequência diária', 'Daily frequency');
  static String get dashboardActivities => _t('Atividades', 'Activities');
  static String get dashboardEmpty => _t(
    'Ainda não há execuções registradas neste período.',
    'No executions recorded in this period yet.',
  );
  static String get repeatSummaryYearly =>
      _t('Repete anualmente', 'Repeats yearly');
  static String get recurringHelp => _t(
    'Aparece hoje e avança sozinho para o próximo dia enquanto estiver pendente, até ser concluído ou cancelado.',
    'Appears today and advances to the next day while pending, until completed or cancelled.',
  );
  static String get taskTypeHelp => _t(
    'Registre algo para fazer, com ou sem data, e acompanhe até concluir.',
    'Record something to do, with or without a date, and track it until done.',
  );
  static String get eventTypeHelp => _t(
    'Compromisso ou acontecimento programado para uma data ou período específico.',
    'An appointment or event scheduled for a specific date or range.',
  );
  static String get postponed => _t('Adiado', 'Postponed');
  static String get advancesDaily => _t('Avança diariamente', 'Advances daily');
  static String get postponedUntil => _t('Adiado até', 'Postponed until');
  static String get recurringPostponedHelp => _t(
    'Enquanto adiado, não avança. Depois da data, volta a ser carregado para o dia atual se continuar pendente.',
    'While postponed, it does not advance. After that date, it returns to today if still pending.',
  );
  static String get statusDoneAction => _t('Concluir', 'Complete');
  static String get statusCancelAction => _t('Cancelar tarefa', 'Cancel task');
  static String get statusCancelEventAction =>
      _t('Cancelar evento', 'Cancel event');
  static String get statusReopenAction => _t('Reabrir', 'Reopen');
  static String get statusUpdatedMessage =>
      _t('Estado atualizado.', 'Status updated.');

  static String get previousPeriod => _t('Período anterior', 'Previous period');
  static String get nextPeriod => _t('Próximo período', 'Next period');
  static String get decreaseDays => _t('Menos dias', 'Fewer days');
  static String get increaseDays => _t('Mais dias', 'More days');

  static String get taskType => _t('Tarefa', 'Task');
  static String get eventType => _t('Evento', 'Event');
  static String get recurringType => _t('Pendência', 'Pending');
  static String get highlightType => _t('Feito', 'Feat');
  static String get eventSymbol => '✮';
  static String get doneInfo => _t(
    'Use para registrar acontecimentos positivos, pequenas conquistas ou coisas boas que aconteceram no seu dia. :)',
    'Use it to record positive moments, small achievements or good things that happened in your day. :)',
  );

  static String get detailsTitle =>
      _t('Detalhes do post-it', 'Post-it details');
  static String get detailsSection => _t('Detalhes', 'Details');
  static String get noDetails =>
      _t('Sem detalhes adicionais.', 'No additional details.');
  static String get periodLabel => _t('Período', 'Period');
  static String get noteExcerptTitle =>
      _t('Trecho copiado da nota', 'Excerpt copied from note');
  static String get linkedNoteTitle => _t('Nota vinculada', 'Linked note');
  static String get close => _t('Fechar', 'Close');
  static String get emptyDay =>
      _t('Nenhum post-it neste dia.', 'No post-its on this day.');
  static String get calendarHint => _t(
    'Toque: selecionar · 2/3 toques: tarefa/evento · segure: prévia · deslize: período/dias',
    'Tap: select · 2/3 taps: task/event · hold: preview · swipe: period/days',
  );
  static String get calendarHintDesktop => _t(
    'Clique: selecionar · clique direito: tarefa/evento/abrir dia · Ctrl+setas: período · Ctrl+/-: dias visíveis · arraste: mover',
    'Click: select · right-click: task/event/open day · Ctrl+arrows: period · Ctrl+/-: visible days · drag: move',
  );
  static String get todayBadge => _t('hoje', 'today');
  static String get continuation => _t('continua', 'continues');

  static String get newPostIt => _t('Novo post-it', 'New post-it');
  static String get editPostIt => _t('Editar post-it', 'Edit post-it');
  static String get fieldTitle => _t('Título', 'Title');
  static String get fieldDetails =>
      _t('Detalhes (opcional)', 'Details (optional)');
  static String get fieldType => _t('Tipo', 'Type');
  static String get fieldDate => _t('Data', 'Date');
  static String get fieldNoDate => _t('Sem data', 'Undated');
  static String get fieldStartDate => _t('Início', 'Start');
  static String get fieldEndDate => _t('Fim', 'End');
  static String get fieldHighlight => _t('Feito', 'Feat');
  static String get save => _t('Salvar', 'Save');
  static String get cancel => _t('Cancelar', 'Cancel');
  static String get edit => _t('Editar', 'Edit');
  static String get delete => _t('Excluir', 'Delete');
  static String get actions => _t('Ações', 'Actions');
  static String get moveToDate => _t('Mover para data…', 'Move to date…');
  static String get changeDuration =>
      _t('Alterar duração…', 'Change duration…');
  static String get moveUp => _t('Subir na ordem', 'Move up');
  static String get moveDown => _t('Descer na ordem', 'Move down');
  static String get resizeStart => _t('Redimensionar início', 'Resize start');
  static String get resizeEnd => _t('Redimensionar fim', 'Resize end');
  static String get deleting => _t('Excluir post-it?', 'Delete post-it?');
  static String get deleteExplanation => _t(
    'O post-it sairá da agenda, mas o histórico e o registro serão preservados no banco.',
    'The post-it leaves the calendar, but history and the record are preserved in the database.',
  );
  static String get confirmDelete => _t('Excluir', 'Delete');
  static String get savedMessage => _t('Post-it salvo.', 'Post-it saved.');
  static String get deletedMessage =>
      _t('Post-it excluído.', 'Post-it deleted.');
  static String get restoredMessage =>
      _t('Post-it restaurado.', 'Post-it restored.');
  static String get undo => _t('Desfazer', 'Undo');
  static String get movedMessage => _t('Post-it movido.', 'Post-it moved.');
  static String get resizedMessage =>
      _t('Duração atualizada.', 'Duration updated.');
  static String get reorderedMessage =>
      _t('Ordem atualizada.', 'Order updated.');

  static String get errorTitleEmpty =>
      _t('Informe um título.', 'Enter a title.');
  static String get errorTitleLong => _t(
    'O título deve ter no máximo 120 caracteres.',
    'The title must be at most 120 characters.',
  );
  static String get errorEventDate =>
      _t('Escolha a data do evento.', 'Choose the event date.');
  static String get errorEndBeforeStart => _t(
    'A data final não pode ser anterior à inicial.',
    'The end date cannot be before the start date.',
  );
  static String get errorEndWithoutStart => _t(
    'Informe a data inicial antes da final.',
    'Enter the start date before the end date.',
  );
  static String get errorIntervalOnTask => _t(
    'Apenas eventos podem ocupar vários dias.',
    'Only events can span multiple days.',
  );
  static String get errorHighlightEvent => _t(
    'Feito só pode ser usado em eventos.',
    'Feat can only be used on events.',
  );
  static String get errorRecurrenceEvent =>
      _t('Somente eventos podem se repetir.', 'Only events can repeat.');
  static String get errorRecurrenceInterval => _t(
    'Informe um intervalo de repetição válido.',
    'Enter a valid repeat interval.',
  );
  static String get errorRecurrenceEndBeforeStart => _t(
    'A data final da repetição não pode ser anterior ao início.',
    'The repeat end date cannot be before the start.',
  );
  static String get errorRecurrenceEndWithoutRecurrence => _t(
    'Defina uma repetição antes da data final.',
    'Set a recurrence before the end date.',
  );
  static String get errorHighlightSingleDay => _t(
    'Feito é um registro de um único dia.',
    'Feat is a single-day record.',
  );
  static String get errorHighlightRecurrence =>
      _t('Feito não pode ser repetido.', 'Feat cannot repeat.');
  static String get errorHighlightTags =>
      _t('Feito não aceita tags.', 'Feat does not accept tags.');
  static String get errorHighlightResolved => _t(
    'Feito já é um registro concluído e não pode ser concluído ou cancelado.',
    'Feat is already a completed record and cannot be completed or cancelled.',
  );
  static String get errorSave => _t(
    'Não foi possível salvar. Verifique os dados e tente novamente.',
    'Could not save. Check the data and try again.',
  );
  static String get errorMove =>
      _t('Não foi possível mover o post-it.', 'Could not move the post-it.');
  static String get errorResize => _t(
    'Não foi possível redimensionar o evento.',
    'Could not resize the event.',
  );
  static String get errorDelete => _t(
    'Não foi possível excluir o post-it.',
    'Could not delete the post-it.',
  );
  static String get errorReorder =>
      _t('Não foi possível alterar a ordem.', 'Could not change the order.');

  static String moreItems(int count) =>
      _language == AppLanguage.en ? '+$count more' : '+$count mais';
  static String get hiddenEventsTitle =>
      _t('Eventos adicionais', 'Additional events');
  static String get hiddenEventsHelp => _t(
    'Eventos que não couberam nas faixas desta semana.',
    'Events that did not fit in this week\'s lanes.',
  );
  static String hiddenEvents(int count) =>
      _language == AppLanguage.en ? '+$count events' : '+$count eventos';

  // Rotinas
  static String get routines => _t('Rotinas', 'Routines');
  static String get routineNew => _t('Nova rotina', 'New routine');
  static String get routineEdit => _t('Editar rotina', 'Edit routine');
  static String get routineIdentification =>
      _t('Identificação', 'Identification');
  static String get routineIdentificationHelp => _t(
    'Dê um nome claro para reconhecer esta rotina.',
    'Give this routine a clear name.',
  );
  static String get routineWhen => _t('Quando acontece', 'When it happens');
  static String get routineWhenHelp => _t(
    'A rotina se repete toda semana nos dias selecionados.',
    'The routine repeats every week on the selected days.',
  );
  static String get routineHow => _t('Como organizar', 'How to organize');
  static String get routineHowHelp => _t(
    'Escolha uma lista simples ou períodos com horários.',
    'Choose a simple list or time blocks.',
  );
  static String get routineRemindersHelp => _t(
    'Lembretes locais para a rotina ou para atividades específicas.',
    'Local reminders for the routine or specific activities.',
  );
  static String get routineRemindersNew => _t(
    'Salve a rotina primeiro para configurar lembretes.',
    'Save the routine first to configure reminders.',
  );
  static String get routineRemindersUnsaved => _t(
    'Salve ou descarte as alterações do formulário antes de abrir os lembretes.',
    'Save or discard the form changes before opening reminders.',
  );
  static String routineRemindersCount(int count) => _language == AppLanguage.en
      ? '$count configured reminder(s).'
      : '$count lembrete(s) configurado(s).';
  static String get routineManageReminders =>
      _t('Configurar lembretes', 'Configure reminders');
  static String get routineModeLocked => _t(
    'O formato de uma rotina existente não pode ser alterado.',
    'The format of an existing routine cannot be changed.',
  );
  static String get routineDaysPresetWeekdays => _t('Dias úteis', 'Weekdays');
  static String get routineDaysPresetWeekend => _t('Fim de semana', 'Weekend');
  static String get routineDaysPresetAll => _t('Todos', 'Every day');
  static String get routineDaysEmpty =>
      _t('Selecione pelo menos um dia.', 'Select at least one day.');
  static String get routineRequiredField => _t('Obrigatório', 'Required');
  static String get routineOptionalField => _t('Opcional', 'Optional');
  static String get routineFirstActivity => _t(
    'Adicione a primeira atividade desta rotina.',
    'Add the first activity to this routine.',
  );
  static String get routineFirstPeriod => _t(
    'Nenhum período ainda. Adicione um período com início e fim.',
    'No periods yet. Add a period with a start and end time.',
  );
  static String get routinePeriods => _t('Períodos', 'Time blocks');
  static String routinePeriodNumber(int number) =>
      _language == AppLanguage.en ? 'Period $number' : 'Período $number';
  static String get routineMode => _t('Formato da rotina', 'Routine format');
  static String get routineSimple => _t('Simples', 'Simple');
  static String get routineComplete => _t('Completa', 'Complete');
  static String get routineSimpleHelp => _t(
    'Lista rápida de afazeres do dia.',
    'A quick list of the day\'s tasks.',
  );
  static String get routineCompleteHelp => _t(
    'Períodos com horários e tarefas por intervalo.',
    'Time blocks with tasks per interval.',
  );
  static String get routineSectionNew => _t('Adicionar período', 'Add period');
  static String get routineSectionTitle => _t('Nome do período', 'Period name');
  static String get routineSectionStart => _t('Início', 'Start');
  static String get routineSectionEnd => _t('Fim', 'End');
  static String get routineSectionAddTime =>
      _t('Dividir período', 'Split period');
  static String get routineSectionNoTime => _t(
    'Defina início e fim para criar o primeiro intervalo.',
    'Set start and end to create the first interval.',
  );
  static String get routineSectionNoIntervals => _t(
    'Nenhum intervalo. Defina os horários do período.',
    'No intervals. Set the period times.',
  );
  static String get routineRemoveTime => _t('Unir períodos', 'Merge periods');
  static String get routineEditTime => _t('Editar divisão', 'Edit division');
  static String get routineMergeTitle => _t('Unir períodos?', 'Merge periods?');
  static String get routineMergeBody => _t(
    'Os dois períodos possuem tarefas. Escolha qual tarefa deve permanecer.',
    'Both periods have tasks. Choose which task to keep.',
  );
  static String get routineKeepLeft =>
      _t('Manter tarefa anterior', 'Keep previous task');
  static String get routineKeepRight =>
      _t('Manter tarefa seguinte', 'Keep following task');
  static String get routineTaskTitle => _t('Tarefa', 'Task');
  static String get routineTaskDetails =>
      _t('Detalhes da tarefa (opcional)', 'Task details (optional)');
  static String get routineNoTask => _t('Sem tarefa', 'No task');
  static String get routineSectionDelete =>
      _t('Excluir período?', 'Delete period?');
  static String get routineSectionDeleteBody => _t(
    'As tarefas deste período serão removidas da rotina.',
    'Tasks in this period will be removed from the routine.',
  );
  static String get routineSectionMissingBoundary =>
      _t('Defina os dois horários do período.', 'Set both period times.');
  static String get routineSectionEndBeforeStart => _t(
    'O fim do período deve ser posterior ao início.',
    'The period end must be after the start.',
  );
  static String get routineSectionInvalidInterval => _t(
    'Os horários do período são inválidos.',
    'The period times are invalid.',
  );
  static String get routineSectionTitleRequired =>
      _t('Informe o nome do período.', 'Enter the period name.');
  static String get selectMonthYear =>
      _t('Selecionar mês e ano', 'Select month and year');
  static String get previousYear => _t('Ano anterior', 'Previous year');
  static String get nextYear => _t('Próximo ano', 'Next year');
  static String get chooseMonth => _t('Escolha um mês', 'Choose a month');
  static String get routineName => _t('Nome da rotina', 'Routine name');
  static String get routineDescription =>
      _t('Descrição (opcional)', 'Description (optional)');
  static String get routineDays => _t('Dias da semana', 'Days of the week');
  static String get routineActivities => _t('Atividades', 'Activities');
  static String get routineAddItem => _t('Adicionar atividade', 'Add activity');
  static String get routineItemTitle => _t('Atividade', 'Activity');
  static String get routineItemDescription => _t(
    'Descrição da atividade (opcional)',
    'Activity description (optional)',
  );
  static String get routineEmpty => _t(
    'Nenhuma rotina criada ainda. Crie uma para organizar a semana.',
    'No routines yet. Create one to organize your week.',
  );
  static String get routineEmptyDay =>
      _t('Nenhuma rotina para este dia.', 'No routines for this day.');
  static String get routineNoItems => _t(
    'Esta rotina ainda não tem atividades.',
    'This routine has no activities yet.',
  );
  static String routineCreatedOn(String date) =>
      _language == AppLanguage.en ? 'Created on $date' : 'Criada em $date';
  static String routineProgress(int done, int total) =>
      _language == AppLanguage.en
      ? '$done of $total done'
      : '$done de $total concluídas';
  static String routineItemCount(int count) =>
      _language == AppLanguage.en ? '$count activities' : '$count atividades';
  static String get routineNoDays =>
      _t('Selecione pelo menos um dia.', 'Select at least one day.');
  static String get routineNameRequired =>
      _t('Informe o nome da rotina.', 'Enter the routine name.');
  static String get routineDeleteTitle =>
      _t('Excluir rotina?', 'Delete routine?');
  static String get routineDeleteBody => _t(
    'A rotina e suas atividades serão excluídas. Os post-its não serão alterados.',
    'The routine and its activities will be deleted. Post-its are not changed.',
  );
  static String get routineDeleteHistoryTitle =>
      _t('Excluir rotina com histórico?', 'Delete routine with history?');
  static String get routineDeleteHistoryBody => _t(
    'Esta rotina possui registros nos gráficos. Escolha o destino do histórico antes de continuar.',
    'This routine has records in the charts. Choose what happens to its history.',
  );
  static String get routineDeleteKeepHistory =>
      _t('Manter histórico', 'Keep history');
  static String get routineDeleteWithHistory =>
      _t('Excluir rotina e histórico', 'Delete routine and history');
  static String get routineDeleteKeepHistoryHelp => _t(
    'Remove a rotina da agenda. Os gráficos continuam mostrando as execuções com os nomes preservados.',
    'Removes the routine from the schedule. Charts keep the executions with preserved names.',
  );
  static String get routineDeleteWithHistoryHelp => _t(
    'Remove a rotina e também as execuções dos gráficos.',
    'Removes the routine and its executions from the charts.',
  );
  static String get routineDeleteHistoryWarning => _t(
    'Excluir o histórico é irreversível.',
    'Deleting the history is irreversible.',
  );
  static String get discardChangesTitle =>
      _t('Descartar alterações?', 'Discard changes?');
  static String get discardChangesBody => _t(
    'As alterações não salvas serão perdidas.',
    'Unsaved changes will be lost.',
  );
  static String get continueEditing =>
      _t('Continuar editando', 'Continue editing');
  static String get discardChanges => _t('Descartar', 'Discard');
  static String get routineHistoryRoutineRemoved =>
      _t('Rotina removida', 'Removed routine');
  static String get routineDeleted =>
      _t('Rotina excluída.', 'Routine deleted.');
  static String get routineSaved => _t('Rotina salva.', 'Routine saved.');
  static String get routineItemRequired =>
      _t('Informe o nome da atividade.', 'Enter the activity name.');
  static String routineDaySummary(int done, int total) =>
      _language == AppLanguage.en
      ? '$done of $total activities done'
      : '$done de $total atividades concluídas';
  static String get routineSwipeHint => _t(
    'Deslize para mudar de dia · arraste pela alça para reordenar.',
    'Swipe to change day · drag the handle to reorder.',
  );
  static String weekdayShort(int weekday) => switch (weekday) {
    1 => _t('Seg', 'Mon'),
    2 => _t('Ter', 'Tue'),
    3 => _t('Qua', 'Wed'),
    4 => _t('Qui', 'Thu'),
    5 => _t('Sex', 'Fri'),
    6 => _t('Sáb', 'Sat'),
    _ => _t('Dom', 'Sun'),
  };

  // Notificações
  static String get settingsNotifications =>
      _t('Notificações', 'Notifications');
  static String get settingsNotificationsHelp => _t(
    'Resumo diário e lembretes locais, sem internet.',
    'Daily summary and local reminders, no internet required.',
  );
  static String get notificationsUnsupported => _t(
    'Notificações locais agendadas estão disponíveis no aplicativo Android. O planner continua funcionando offline nas demais plataformas.',
    'Scheduled local notifications are available in the Android app. The planner still works offline on other platforms.',
  );
  static String get notificationsEnabled =>
      _t('Ativar notificações', 'Enable notifications');
  static String get notificationsEnabledHelp => _t(
    'Mostra o resumo do dia e os lembretes configurados.',
    'Shows the daily summary and configured reminders.',
  );
  static String get notificationsPermissionDenied => _t(
    'Permissão de notificações não concedida.',
    'Notification permission was not granted.',
  );
  static String get notificationDailyTitle =>
      _t('Hoje no Stick2Planner', 'Today in Stick2Planner');
  static String get notificationReminderTitle => _t('Lembrete', 'Reminder');
  static String get notificationTestTitle =>
      _t('Teste de notificação', 'Notification test');
  static String get notificationTestBody => _t(
    'Se você está vendo isto, as notificações locais estão funcionando.',
    'If you can see this, local notifications are working.',
  );
  static String get notificationTestScheduledTitle =>
      _t('Teste agendado', 'Scheduled test');
  static String get notificationTestScheduledBody => _t(
    'Notificação agendada disparada 10 segundos depois.',
    'Scheduled notification fired 10 seconds later.',
  );
  static String get notificationsTest =>
      _t('Enviar notificação de teste', 'Send test notification');
  static String get notificationsTestSent => _t(
    'Teste enviado. Outra notificação chegará em 10 s.',
    'Test sent. Another notification will arrive in 10 s.',
  );
  static String get notificationsTestFailed => _t(
    'Não foi possível enviar a notificação de teste. Verifique a permissão.',
    'Could not send the test notification. Check the permission.',
  );
  static String get notificationsExactDenied => _t(
    'Alarmes exatos não autorizados; usando agendamento aproximado.',
    'Exact alarms not authorized; using approximate scheduling.',
  );
  static String notificationSummaryMore(int count) =>
      _language == AppLanguage.en ? '+$count more' : '+$count mais';
  static String notificationReminderBody(String title, int minutes) =>
      _language == AppLanguage.en
      ? '$title in $minutes minutes'
      : '$title em $minutes minutos';
  static String get reminderLabel => _t('Lembrete', 'Reminder');
  static String get reminderNone => _t('Sem lembrete', 'No reminder');
  static String reminderMinutes(int minutes) => _language == AppLanguage.en
      ? '$minutes min before'
      : '$minutes min antes';
  static String get reminderNeedsTime => _t(
    'Defina um horário para usar lembretes.',
    'Set a time to use reminders.',
  );

  // Campos contextuais
  static String get resolvedFieldsHidden => _t(
    'Datas, horário e recorrência ficam ocultos enquanto o item está concluído ou cancelado. Reabra para editar.',
    'Dates, time and recurrence are hidden while the item is done or cancelled. Reopen it to edit.',
  );

  // Navegação compacta
  static String get configShort => _t('Config', 'Config');
  static String get syncShort => _t('Sync', 'Sync');

  // Listas: arrastar e excluir com pressão contínua
  static String get dragToReorder =>
      _t('Arraste para reordenar', 'Drag to reorder');
  static String get dragToReorderDesktop => _t(
    'Arraste a alça ou use Alt+↑/↓ para reordenar',
    'Drag the handle or use Alt+↑/↓ to reorder',
  );
  static String get holdToDelete =>
      _t('Mantenha pressionado para excluir', 'Press and hold to delete');
  static String get holdToDeleteHint => _t(
    'O anel completa e o item é excluído ao soltar.',
    'The ring fills and the item is deleted when you release.',
  );
}
