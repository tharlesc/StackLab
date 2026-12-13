# Pendências priorizadas

Legenda: **P0** = brecha explorável agora · **P1** = alto risco · **P2** = conformidade/governança.
Itens ✅ foram resolvidos nesta rodada (ver `STATUS.md`).

| ID | Prioridade | Pendência | Recomendação | Status |
|---|---|---|---|---|
| G-00 | P0 | RPCs SECURITY DEFINER abertas para `anon` permitiam criar master e trocar senha de qualquer conta | Migração `20261213000000` | ✅ (aplicar no Supabase) |
| G-00b | P0 | Senha temporária em texto puro legível via `profiles` | Migração + app | ✅ |
| G-00c | P0 | Cliente gravado como `operador` (podia criar e editar RDO) | Migração | ✅ |
| G-01 | P1 | Bucket `rdo-fotos` era **público**: qualquer URL vazada expunha fotos com geolocalização, sem expirar | Bucket privado + URLs assinadas (1h) emitidas em lote; `rdo_fotos.url` sempre NULL | ✅ migração `20261213000001` + app |
| G-02 | P1 | Cadastro público do Supabase Auth provavelmente ativo: qualquer pessoa cria perfil `operador` e lê nome/e-mail dos masters | Desativar signups no painel (o app não usa mais `signUp`) | Pendente: painel |
| G-03 | P1 | Tokens de sessão e rascunhos (com fotos e coordenadas) em `AsyncStorage` sem criptografia | Sessão: `expo-secure-store` com adaptador em chunks (limite de 2 KB). Rascunhos: criptografar com chave no SecureStore e apagar ao fazer logout | Pendente |
| G-04 | P1 | Texto livre de acidentes pode conter dado de saúde (Art. 11) | Orientar no app a não registrar diagnóstico ou nome em `acidente`; avaliar RIPD | Pendente: produto/jurídico |
| G-05 | P1 | `profiles_select` deixa qualquer autenticado ler e-mail e CREA de todos os masters | Expor só `id, nome, cargo` por uma view ou RPC; restringir a policy | Pendente |
| G-06 | P2 | Monitoramento de presença (`is_online`) sem LIA nem transparência ao trabalhador | Fazer a LIA (`lgpd-legal-basis`) e informar na política | Pendente |
| G-07 | P1 se for publicado | Servidor Express sem autenticação nem autorização (`authorId` vem do corpo; rotas de aprovação abertas) | Não expor publicamente. Se for usado: middleware JWT do Supabase + checagem de papel por rota | Pendente |
| G-08 | P2 | Trilha de auditoria sem âncora externa (WORM/SIEM) | Job diário publicando `(seq, hash)` em armazenamento imutável externo | Pendente |
| G-09 | P2 | Sem canal ou fluxo de direitos do titular (Art. 18) | `lgpd-dsar`: exportação e correção de dados do próprio usuário; exclusão com bloqueio quando houver retenção legal | Pendente |
| G-10 | P2 | Sem Encarregado/canal, ROPA, Política de Privacidade, DPA com o Supabase ou análise de transferência internacional | Rodar `lgpd-dpo-encarregado`, `lgpd-ropa`, `lgpd-privacy-policy`, `lgpd-dpa`, `lgpd-international-transfer` | ⏸ Checkpoint jurídico |
| G-11 | P2 | Sem runbook de incidente (Res. CD/ANPD 15/2024: 3 dias úteis) | `lgpd-incident-response` em modo preparatório | Pendente |
| G-12 | P2 | `console.error` com objetos de erro do Supabase pode levar dados para logs de dispositivo ou crash reporters | Logar só `code`/`message` | Pendente |
