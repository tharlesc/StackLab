# Mapa de dados pessoais (preliminar, extraído do código)

> Inventário reverso por `lgpd-data-mapping`. As bases legais são **sugestões técnicas** a validar com o jurídico (`lgpd-legal-basis`).

| Atividade | Dados | Titulares | Onde fica | Quem acessa | Base legal sugerida |
|---|---|---|---|---|---|
| Conta de acesso | nome, e-mail, cargo, CREA, avatar, papel, ativo | Engenheiros, operadores, clientes/fiscais | `auth.users`, `public.profiles` | O próprio usuário; master; todos os autenticados veem nome/e-mail dos masters | Execução de contrato (Art. 7º, V) |
| Presença online | `is_online`, `last_sync_at` | Usuários | `public.profiles` | Master | Legítimo interesse (Art. 7º, IX). **Exige LIA**, pois é monitoramento de trabalhador |
| Efetivo da obra | nome do trabalhador, função, empresa, horas trabalhadas | Trabalhadores da obra, inclusive terceirizados, **sem conta no app** | `public.rdo_efetivo` | Autor do RDO; master; cliente (após aprovação) | Obrigação legal/regulatória do diário de obra (Art. 7º, II) ou execução de contrato (validar) |
| Fotos georreferenciadas | imagem (pode conter pessoas), latitude/longitude, precisão, endereço, data e hora, autor | Operadores e pessoas fotografadas | Storage `rdo-fotos` (bucket privado), `public.rdo_fotos` | Autor do RDO, master, membros da obra (cliente só após aprovação), via URL assinada de 1h | Execução de contrato / exercício regular de direitos (Art. 7º, VI) |
| Ocorrências / acidentes | texto livre (`rdo_fatos.descricao`, tipo `acidente`) | Trabalhadores | `public.rdo_fatos` | Autor, master, cliente | ⚠ Pode conter **dado sensível de saúde** (Art. 11). Base: Art. 11, II, "a" ou "d" (validar) |
| Assinatura do master | `assinatura_hash`, `aprovado_por`, `aprovado_em` | Masters | `public.rdos` | Partes da obra | Exercício regular de direitos (Art. 7º, VI) |
| Trilha de auditoria | IDs de quem agiu e do alvo, ação, data e hora (sem PII em claro) | Usuários | `public.security_audit_log` | Master | Legítimo interesse / Art. 6º, X |
| Rascunhos offline | RDO completo, inclusive fotos e coordenadas | Os mesmos acima | `AsyncStorage` do aparelho (**sem criptografia**) | Quem tiver acesso ao aparelho | Execução de contrato |
| Sessão | access e refresh token do Supabase | Usuários | `AsyncStorage` do aparelho (**sem criptografia**) | Quem tiver acesso ao aparelho | Execução de contrato |

## Terceiros (operadores)

| Fornecedor | Papel | Dados | Transferência internacional |
|---|---|---|---|
| Supabase Inc. | Operador (banco, auth, storage, realtime) | Todos os acima | **Provável** (empresa dos EUA; depende da região do projeto). Ver `lgpd-international-transfer` (Res. 19/2024) |
| Expo / EAS (se houver builds ou atualizações OTA) | Operador | Metadados de dispositivo | A verificar |
