// Ponto único para registrar falhas inesperadas. Hoje só usa o console;
// futuramente pode enviar para um serviço de monitoramento (ex.: Sentry).
export function reportError(context: string, error: unknown) {
  console.error(`[Zelupia] ${context}`, error);
}

export function friendlyError(error: unknown) {
  const message =
    error && typeof error === 'object' && 'message' in error
      ? String(error.message)
      : 'Não foi possível concluir. Tente novamente.';
  if (/Invalid login credentials/i.test(message)) return 'E-mail ou senha incorretos.';
  if (/already registered|already been registered/i.test(message))
    return 'Este e-mail já está cadastrado. Entre ou recupere seu acesso.';
  if (/Email not confirmed/i.test(message)) return 'Confirme seu e-mail antes de entrar.';
  if (/fetch failed|Failed to fetch|NetworkError/i.test(message))
    return 'Não foi possível conectar ao serviço. Confira sua conexão e tente novamente.';
  if (/rate limit|too many requests/i.test(message)) return 'Muitas tentativas. Aguarde um pouco e tente novamente.';
  // Regras específicas antes da genérica "violates ... constraint", que também casaria com elas.
  if (/exclusion constraint|conflicting key/i.test(message))
    return 'Este período se sobrepõe a outro horário. Escolha um período livre.';
  if (/duplicate key/i.test(message)) return 'Esse registro já existe.';
  if (/23514|check constraint|violates.*constraint/i.test(message))
    return 'Confira os valores preenchidos e os limites indicados no formulário.';
  if (/permission denied/i.test(message)) return 'Sua conta não tem permissão para esta ação.';
  if (/Could not find the function|schema cache|column .* does not exist/i.test(message))
    return 'O serviço precisa de uma atualização. Entre em contato com o suporte.';
  if (/UPDATE requires a WHERE clause/i.test(message))
    return 'Não foi possível salvar a alteração. Entre em contato com o suporte.';
  if (/should be different|different from the old/i.test(message))
    return 'A nova senha precisa ser diferente da anterior.';
  if (/Password should|weak password|weak_password/i.test(message))
    return 'Use pelo menos 10 caracteres, com letra maiúscula, letra minúscula e número.';
  if (/AAL2 session is required/i.test(message))
    return 'Sua conta usa verificação em duas etapas: confirme o código do aplicativo autenticador para trocar a senha.';
  if (/REAUTH_REQUIRED/.test(message)) return 'Por segurança, confirme sua senha para continuar.';
  return message;
}
