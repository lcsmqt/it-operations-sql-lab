# IT Operations SQL Lab

## Permissões de banco de dados

### Visão Geral

Este documento descreve as permissões de banco de dados para o projeto IT Operations SQL Lab. As permissões são definidas para garantir que os usuários tenham acesso apenas às tabelas e funções necessárias para suas funções.

### Funções de Usuário

#### it_analyst

- **Descrição**: Analista de TI com permissões de leitura apenas.
- **Permissões**:
  - SELECT em todas as tabelas do schema it_ops.
  - SELECT em todas as sequências do schema it_ops.
  - Acesso de conexão ao banco de dados it_operations.
  - Uso do schema it_ops.

#### it_operator

- **Descrição**: Operador de TI com permissões de leitura e escrita.
- **Permissões**:
  - SELECT, INSERT, UPDATE em todas as tabelas do schema it_ops.
  - Uso de todas as sequências do schema it_ops.
  - Execução de funções específicas para operações de TI.
  - Acesso de conexão ao banco de dados it_operations.
  - Uso do schema it_ops.

#### it_dba

- **Descrição**: Administrador de banco de dados com permissões completas.
- **Permissões**:
  - Todas as permissões em todas as tabelas do schema it_ops.
  - Todas as permissões em todas as sequências do schema it_ops.
  - Todas as permissões em todas as funções do schema it_ops.
  - Permissão de monitoramento pg_monitor.
  - Acesso de conexão ao banco de dados it_operations.
  - Uso do schema it_ops.

### Usuários de Login

#### ana_analyst

- **Descrição**: Usuário de login para o analista de TI.
- **Permissões**:
  - Membro da função it_analyst.

#### op_suporte

- **Descrição**: Usuário de login para o operador de TI.
- **Permissões**:
  - Membro da função it_operator.

#### dba_lucas

- **Descrição**: Usuário de login para o administrador de banco de dados.
- **Permissões**:
  - Membro da função it_dba.

### Permissões Padrão

- **Descrição**: Permissões padrão para objetos criados no futuro.
- **Permissões**:
  - SELECT em todas as tabelas para it_analyst.
  - SELECT, INSERT, UPDATE em todas as tabelas para it_operator.
  - Todas as permissões em todas as tabelas para it_dba.
  - Uso e SELECT em todas as sequências para it_operator.

### Row Level Security (RLS)

- **Descrição**: Segurança de nível de linha para isolar dados por usuário.
- **Políticas**:
  - pol_incidents_proprios: Política para isolar incidentes por usuário.

### Verificação de Permissões

Para verificar as permissões concedidas, você pode usar a seguinte consulta:

```sql
SELECT grantee, table_name, privilege_type
FROM information_schema.role_table_grants
WHERE table_schema = 'it_ops' AND grantee LIKE 'it_%'
ORDER BY grantee, table_name, privilege_type;
```
