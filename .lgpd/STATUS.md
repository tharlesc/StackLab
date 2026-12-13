# LGPD — Status do StackLab (RDO Mobile)

> Gerado com a skill `lgpd-audit` (goul4rt/lgpd-skills) em 2026-12-13.
> Auditoria **de código** (schemas, RLS, RPCs, app e servidor). **Não substitui revisão jurídica.**

## Enquadramento (premissas a confirmar)

| Item | Premissa adotada | Confirmar com |
|---|---|---|
| Cenário | **C — Híbrido** (base em uso + features novas) | Produto |
| Porte | **Não definido**: ATPP (Res. CD/ANPD 2/2022) ou regime padrão | Jurídico/financeiro |
| Menores (ECA Digital, Lei 15.211/2025) | **Não aplicável**: app B2B para equipes de obra, sem cadastro aberto ao público | Produto |
| Papel do StackLab | **Controlador** dos dados de usuários; **operador** dos dados que a construtora registra no RDO | Jurídico |

## Arquitetura de dados real

- **Produção:** app Expo → **Supabase** (Postgres + Auth + Storage + Realtime). Toda autorização está no RLS.
- **Servidor Express/Prisma/SQLite (`server/`):** não é chamado pelo app. **Não tem autenticação**. Ver `gaps.md` G-07.

## Controles implementados nesta rodada

| # | Controle | Onde | Base |
|---|---|---|---|
| C1 | RPCs `create_client_user`/`reset_client_password` restritas a master ativo, sem `anon`, sem sobrescrever conta existente, sem resetar master | `supabase/migrations/20261213000000_security_lgpd_hardening.sql` | Art. 46 (segurança) |
| C2 | Senha temporária forte (12 caracteres, `gen_random_bytes`) gerada no banco e exibida uma única vez; `temp_password` zerada e bloqueada por trigger | migração + `client/src/services/modules/supabaseDataService.ts` | Art. 46; Art. 6º, VII |
| C3 | Papel `client` real no banco: cliente só lê RDO aprovado e não grava mais RDO | migração (`is_obra_operador` × `is_obra_membro`) | Art. 6º, III (necessidade); Art. 46 |
| C4 | Usuário desativado perde a leitura mesmo com token válido | migração (`is_active_user`) | Art. 46 |
| C5 | Papel do usuário no app vem só de `profiles` (não de `user_metadata`, que o próprio usuário edita) | `client/src/services/modules/authService.ts` | Art. 46 |
| C6 | Primeiro acesso não termina se a troca de senha falhar; senha mínima de 8 caracteres | `AuthContext.tsx`, `FirstAccessModal` | Art. 46 |
| C7 | Trilha de auditoria `security_audit_log` append-only, com hash encadeado e serializada: criação de usuário, reset de senha, papel, ativação, exclusão de perfil e status de RDO; sem PII em claro | migração | Art. 6º, X (boa prática; hash chain não é exigência legal expressa) |
| C8 | RLS com `(select ...)`: `is_master()`/`auth.uid()` avaliados uma vez por consulta, não por linha | migração | Desempenho (gargalo) |
| C9 | Upload do servidor: extensão vinda do MIME validado (fecha XSS armazenado via `.html`); `/uploads` com `nosniff` + CSP sandbox | `server/src/modules/photos/photos.routes.ts`, `server/src/app.ts` | Art. 46 |
| C10 | Servidor recusa subir em produção com `JWT_SECRET` padrão ou CORS `*`; stack trace só com `NODE_ENV=development` | `server/src/config/env.ts`, `error.middleware.ts` | Art. 46 |
| C11 | `server/uploads/` fora do git (fotos são dados pessoais) | `.gitignore` | Art. 46 |
| C12 | Bucket `rdo-fotos` **privado**: leitura só por URL assinada de 1h, emitida após o RLS (`can_read_rdo`). Assinatura em lote (1 requisição a cada 100 fotos) com cache em memória, renovação automática quando a URL vence e limpeza do cache no logout. Nenhuma URL permanente é gravada no banco | `supabase/migrations/20261213000001_private_rdo_photos.sql`, `client/src/utils/rdoPhotoUtils.ts`, `ResilientPhoto.tsx`, `supabaseDataService.ts` | Art. 46; Art. 6º, III |

## Para aplicar

1. Executar no SQL Editor do Supabase, nesta ordem: `20261213000000_security_lgpd_hardening.sql` e `20261213000001_private_rdo_photos.sql`. A segunda deve rodar **depois** de publicar o app novo: versões antigas exibem "Foto indisponível" com o bucket privado.
2. No painel do Supabase, em Authentication: **desativar "Allow new users to sign up"** e definir a senha mínima em 8 ou mais caracteres.
3. Publicar a nova versão do app. Versões antigas perdem a criação e o reset de usuário, porque as RPCs antigas foram removidas de propósito.

## Checkpoints com revisão humana pendente ⏸

- ROPA, RIPD, Política de Privacidade e Encarregado: **não gerados**. Exigem as respostas do enquadramento acima e validação jurídica.

Ver também: [`data-map.md`](data-map.md), [`gaps.md`](gaps.md), [`retention.md`](retention.md).
