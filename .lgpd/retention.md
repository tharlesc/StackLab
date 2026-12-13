# Retenção (proposta técnica, validar com o jurídico)

| Dado | Prazo sugerido | Fundamento a validar | Ao fim do prazo |
|---|---|---|---|
| RDO aprovado e tabelas filhas, fotos | Vida útil da obra + 5 anos (responsabilidade técnica; Art. 618 CC = 5 anos de garantia da obra) | Art. 16, I (obrigação legal) / Art. 7º, VI | Anonimizar `rdo_efetivo.nome` e coordenadas; manter os dados técnicos |
| Rascunho nunca enviado | 90 dias sem edição | Necessidade (Art. 6º, III) | Excluir, inclusive os objetos no Storage |
| Perfil de usuário desativado | Enquanto houver RDO assinado por ele | Art. 16, I | Minimizar para nome + CREA |
| `security_audit_log` | 5 anos | Art. 6º, X; prescrição | Exportar para arquivo frio. A tabela é append-only: o expurgo exige procedimento administrativo documentado |
| Log de incidentes | **5 anos (exigência expressa)** | Art. 10, Res. CD/ANPD 15/2024 | — |
| Logs de acesso à aplicação | Mínimo de 6 meses | Art. 15, Marco Civil | Excluir |
| Rascunho local no aparelho | Até o envio ou o logout | Necessidade | Excluir |
