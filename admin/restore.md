# IT Operations SQL Lab

## Restaurar o banco de dados

Para restaurar um backup completo do banco de dados PostgreSQL:

```bash
psql -U postgres -d postgres -c "DROP DATABASE IF EXISTS it_operations;"
psql -U postgres -d postgres -c "CREATE DATABASE it_operations;"
pg_restore -U postgres -d it_operations -Fc backup_it_operations.dump
```

Para restaurar um backup apenas do schema it_ops:

```bash
psql -U postgres -d it_operations -c "DROP SCHEMA IF EXISTS it_ops CASCADE;"
pg_restore -U postgres -d it_operations -n it_ops -Fc backup_it_ops.dump
```

## Restaurar backup com Docker

Para restaurar um backup usando o Docker:

```bash
docker compose exec postgres psql -U postgres -d postgres -c "DROP DATABASE IF EXISTS it_operations;"
docker compose exec postgres psql -U postgres -d postgres -c "CREATE DATABASE it_operations;"
docker compose exec postgres pg_restore -U postgres -d it_operations -Fc /backups/backup_it_operations.dump
```

## Restaurar backup do schema it_ops com Docker

Para restaurar um backup apenas do schema it_ops usando o Docker:

```bash
docker compose exec postgres psql -U postgres -d it_operations -c "DROP SCHEMA IF EXISTS it_ops CASCADE;"
docker compose exec postgres pg_restore -U postgres -d it_operations -n it_ops -Fc /backups/backup_it_ops.dump
```
