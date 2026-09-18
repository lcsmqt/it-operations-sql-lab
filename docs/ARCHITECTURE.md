# IT Operations SQL Lab

## Arquitetura

### Visão Geral

O IT Operations SQL Lab é um projeto de laboratório de banco de dados PostgreSQL focado em gerenciamento de operações de TI. O projeto demonstra conceitos de banco de dados relacionais, incluindo normalização, relacionamentos, consultas complexas e segurança.

### Componentes Principais

#### Banco de Dados

- **PostgreSQL 16**: O banco de dados principal do projeto.
- **Schema it_ops**: O schema principal que contém todas as tabelas e funções do projeto.
- **Tabelas**:
  - locations: Locais físicos onde ficam pessoas e ativos.
  - departments: Departamentos da empresa, ancorados em um local principal.
  - employees: Colaboradores; gestor_id cria a hierarquia organizacional.
  - asset_types: Domínio de tipos de ativo (notebook, switch, servidor, licença...).
  - assets: Itens de configuração (CIs) do CMDB.
  - incidents: Registros de incidentes de TI (ITIL simplificado).
  - changes: Requisições de mudança (RFC) vinculadas a ativos e, opcionalmente, a incidentes.
  - audit_log: Trilha imutável de auditoria gravada por triggers AFTER.

#### Ferramentas e Tecnologias

- **Docker**: Usado para criar um ambiente de desenvolvimento consistente.
- **Docker Compose**: Usado para definir e executar aplicações multi-container.
- **Adminer**: Cliente web leve para inspecionar o banco de dados.
- **Python**: Usado para testes e validações.

### Fluxo de Trabalho

1. **Instalação**: Clone o repositório e execute `docker-compose up -d` para iniciar o banco de dados.
2. **Configuração**: Execute os scripts na pasta `schema` para criar o esquema.
3. **Carregamento de Dados**: Carregue os dados de amostra com `psql -h localhost -p 5432 -U postgres -d it_operations -f data/01_seed.sql`.
4. **Testes**: Execute os testes na pasta `tests` para verificar a integridade do banco de dados.
5. **Uso**: Conecte-se ao banco de dados usando `psql -h localhost -p 5432 -U postgres -d it_operations` e execute consultas na pasta `queries`.

### Segurança

- **Funções de Usuário**: `it_analyst`, `it_operator`, `it_dba` com permissões limitadas.
- **Log de Auditoria**: Trilha imutável de auditoria para todas as operações sensíveis.
- **Controle de Acesso**: Baseado em função para garantir que os usuários tenham acesso apenas às tabelas e funções necessárias.

### Testes

- **Testes de Esquema**: Verificam a integridade do esquema do banco de dados.
- **Testes de Consultas**: Verificam o desempenho e a corretude das consultas.
- **Validador Python**: Script Python para validar a estrutura e o conteúdo do banco de dados.

### Documentação

- **README.md**: Documentação principal do projeto.
- **CONTRIBUTING.md**: Guias para contribuir com o projeto.
- **ER.md**: Diagrama de entidade-relacionamento do banco de dados.
- **INTERVIEW_GUIDE.md**: Guia de entrevista com perguntas e respostas.
- **LEARNING_GUIDE.md**: Guia de aprendizado com recursos e dicas.

### Estrutura do Projeto

```

```

## Plano Futuro

- Adicionar mais funcionalidades de ITAM.
- Implementar um painel de controle.
- Adicionar mais testes e validações.

## Lições Aprendidas

- Importância da normalização de banco de dados.
- Benefícios de usar índices apropriados.
- Importância de testes de desempenho.
- Segurança de banco de dados.

## Autor

Lucas Mesquita
