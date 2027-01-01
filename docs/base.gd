extends Node2D

const CAMINHO_TIMELINE := "res://Player_criando.dtl"

var _callback
var _narracao_ativa := true
var _ultima_fala_narrada := ""
var _ultima_opcao_narrada := ""
var _tempo_check_narracao := 0.0

func _ready():
	$BotaoFalar.pressed.connect(_ao_clicar_falar)
	$BotaoOuvir.pressed.connect(_ao_clicar_ouvir)
	if Dialogic.has_signal("signal_event"):
		Dialogic.signal_event.connect(_ao_receber_sinal_dialogic)
	if Dialogic.has_signal("timeline_ended"):
		Dialogic.timeline_ended.connect(_ao_terminar_timeline)
	if OS.has_feature("web"):
		_callback = JavaScriptBridge.create_callback(_ouviu)
		var janela = JavaScriptBridge.get_interface("window")
		janela.aoOuvirComando = _callback

func _process(delta: float) -> void:
	if not _narracao_ativa:
		return
	_tempo_check_narracao += delta
	if _tempo_check_narracao < 0.15:
		return
	_tempo_check_narracao = 0.0
	_verificar_narracao_dialogic()

func _verificar_narracao_dialogic() -> void:
	if Dialogic.current_timeline == null:
		_ultima_fala_narrada = ""
		_ultima_opcao_narrada = ""
		return

	var texto_atual := _buscar_texto_dialogic_visivel(get_tree().root)
	if texto_atual != "" and "<NOT FOUND>" not in texto_atual and texto_atual != _ultima_fala_narrada:
		_ultima_fala_narrada = texto_atual
		falar_texto(texto_atual)

	_verificar_opcoes_dialogic()

func _verificar_opcoes_dialogic() -> void:
	var opcoes: Array[String] = []
	_coletar_botoes_dialogic(get_tree().root, opcoes)

	if opcoes.is_empty():
		_ultima_opcao_narrada = ""
		return

	var resumo := "Opções: " + ", ".join(opcoes)
	if resumo == _ultima_opcao_narrada:
		return

	_ultima_opcao_narrada = resumo
	# false para entrar na fila depois da fala da pergunta; mude para true se quiser cortar a fala
	falar_texto(resumo, false)

func _coletar_botoes_dialogic(no: Node, saida: Array[String]) -> void:
	if no is BaseButton and no.is_visible_in_tree() and not no.disabled:
		var caminho := String(no.get_path()).to_lower()
		var nome_no := String(no.name).to_lower()
		if "dialogic" in caminho or "choice" in nome_no or "option" in nome_no:
			var rotulo := ""
			if "text" in no:
				rotulo = String(no.get("text")).strip_edges()
			if rotulo == "":
				rotulo = _buscar_texto_em_filhos(no)
			if rotulo != "" and rotulo not in saida:
				saida.append(rotulo)

	for filho in no.get_children():
		_coletar_botoes_dialogic(filho, saida)

func _buscar_texto_em_filhos(no: Node) -> String:
	for filho in no.get_children():
		if filho is Label or filho is RichTextLabel:
			if filho.is_visible_in_tree():
				var t := ""
				if filho.has_method("get_parsed_text"):
					t = String(filho.get_parsed_text()).strip_edges()
				else:
					t = String(filho.get("text")).strip_edges()
				if t != "":
					return t
		var achado := _buscar_texto_em_filhos(filho)
		if achado != "":
			return achado
	return ""

func _buscar_texto_dialogic_visivel(no: Node) -> String:
	if no is RichTextLabel and no.is_visible_in_tree():
		var nome_no := String(no.name).to_lower()
		var caminho := String(no.get_path()).to_lower()
		if "dialogic" in caminho or "text" in nome_no or "dialogue" in nome_no:
			var t := ""
			if no.has_method("get_parsed_text"):
				t = String(no.get_parsed_text()).strip_edges()
			else:
				t = no.text.strip_edges()
			if t.length() >= 2:
				return t

	for filho in no.get_children():
		var achado := _buscar_texto_dialogic_visivel(filho)
		if achado != "":
			return achado
	return ""

func falar_texto(texto: String, interromper := true) -> void:
	if not _narracao_ativa:
		return
	var limpo := texto.strip_edges()
	if limpo == "":
		return
	if not OS.has_feature("web"):
		print("[NARRAÇÃO] ", limpo)
		return
	var js_texto := JSON.stringify(limpo)
	var js_cancel := "if (speechSynthesis.speaking || speechSynthesis.pending) { speechSynthesis.cancel(); }" if interromper else ""
	JavaScriptBridge.eval("""
		%s
		setTimeout(function() {
			var u = new SpeechSynthesisUtterance(%s);
			u.lang = 'pt-BR';
			u.rate = 1.0;
			u.onerror = function(e) { console.error('TTS erro:', e.error); };
			speechSynthesis.speak(u);
		}, 40);
	""" % [js_cancel, js_texto])

func parar_narracao() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("speechSynthesis.cancel();")

func _ao_clicar_falar():
	falar_texto("Olá, bem-vinda à botica.")

func _ao_clicar_ouvir():
	if not OS.has_feature("web"):
		print("A voz só funciona na versão web.")
		return
	parar_narracao()
	$Resultado.text = "Ouvindo..."
	JavaScriptBridge.eval("""
		var R = window.SpeechRecognition || window.webkitSpeechRecognition;
		if (!R) {
			window.aoOuvirComando('NAO SUPORTADO neste navegador');
		} else {
			var r = new R();
			r.lang = 'pt-BR';
			r.interimResults = false;
			r.maxAlternatives = 1;
			r.onresult = function(e) { window.aoOuvirComando(e.results[0][0].transcript); };
			r.onerror = function(e) { window.aoOuvirComando('ERRO: ' + e.error); };
			r.start();
		}
	""")

func _ouviu(args):
	$Resultado.text = str(args[0])

func _on_static_body_2d_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Dialogic.current_timeline != null:
			return
		if ResourceLoader.exists(CAMINHO_TIMELINE):
			Dialogic.start(CAMINHO_TIMELINE)
		else:
			push_warning("Timeline não encontrada em: " + CAMINHO_TIMELINE)

func _ao_receber_sinal_dialogic(argumento: String) -> void:
	if argumento == "formatar_nome":
		_normalizar_nome_player()
	elif argumento.begins_with("narrar:"):
		var fala := argumento.substr("narrar:".length())
		falar_texto(fala)

func _ao_terminar_timeline() -> void:
	_normalizar_nome_player()
	_ultima_fala_narrada = ""
	_ultima_opcao_narrada = ""
	parar_narracao()

func _normalizar_nome_player() -> void:
	if Dialogic.VAR == null:
		return
	var atual = Dialogic.VAR.get_variable("Player.nome", null)
	if atual == null:
		return
	var limpo := str(atual).strip_edges()
	if limpo == "":
		return
	var formatado := _capitalizar_nome(limpo)
	Dialogic.VAR.set_variable("Player.nome", formatado)

func _capitalizar_nome(texto: String) -> String:
	var conectores := ["da", "de", "do", "das", "dos", "e"]
	var partes := texto.to_lower().split(" ", false)
	for i in range(partes.size()):
		var p := partes[i]
		if i > 0 and p in conectores:
			continue
		if p.length() > 0:
			partes[i] = p.substr(0, 1).to_upper() + p.substr(1)
	return " ".join(partes)
