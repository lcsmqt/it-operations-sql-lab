# IT Operations SQL Lab

## Backup do banco de dados

Para realizar um backup completo do banco de dados PostgreSQL:

```bash
pg_dump -U postgres -d it_operations -Fc -f backup_it_operations.dump
```

Para realizar um backup apenas do schema it_ops:

```bash
pg_dump -U postgres -d it_operations -n it_ops -Fc -f backup_it_ops.dump
```

## Restaurar o banco de dados

Para restaurar um backup completo:

```bash
pg_restore -U postgres -d it_operations -Fc backup_it_operations.dump
```

Para restaurar um backup apenas do schema it_ops:

```bash
pg_restore -U postgres -d it_operations -n it_ops -Fc backup_it_ops.dump
```

## Backup automatizado com Docker

Para realizar um backup automatizado usando o Docker:

```bash
docker compose exec postgres pg_dump -U postgres -d it_operations -Fc -f /backups/backup_it_operations_$(date +%Y%m%d).dump
```

## Restaurar backup automatizado com Docker

Para restaurar um backup automatizado usando o Docker:

```bash
docker compose exec postgres pg_restore -U postgres -d it_operations -Fc /backups/backup_it_operations_$(date +%Y%m%d).dump
```
