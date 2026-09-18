```mermaid
erDiagram

    locations ||--o{ departments : "tem"
    locations ||--o{ employees : "tem"
    locations ||--o{ assets : "tem"
    departments ||--o{ employees : "tem"
    employees ||--o{ employees : "gerencia"
    employees ||--o{ assets : "custodia"
    employees ||--o{ incidents : "reporta"
    employees ||--o{ incidents : "atribui"
    employees ||--o{ changes : "solicita"
    employees ||--o{ changes : "aprova"
    asset_types ||--o{ assets : "define"
    assets ||--o{ incidents : "tem"
    assets ||--o{ changes : "afeta"
    incidents ||--o{ changes : "resolve"
    incident_severities ||--o{ incidents : "classifica"

```
