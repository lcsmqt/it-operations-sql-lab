-- ============================================================================
-- 01_seed.sql  |  IT Operations SQL Lab
-- Objetivo: carga de dados realista (nomes e enderecos brasileiros) suficiente
--           para exercitar analytics: 6 locais, 7 departamentos, 26 pessoas,
--           48 ativos, 56 incidentes e 18 mudancas.
-- Estrategia: as FKs sao resolvidas por codigo de negocio (JOIN em VALUES),
--             porque as PKs sao GENERATED ALWAYS AS IDENTITY.
-- ============================================================================

SET search_path TO it_ops, public;

-- Toda a carga em uma unica transacao: se qualquer constraint falhar,
-- o banco volta ao estado anterior (atomicidade).
BEGIN;

-- ---------------------------------------------------------------------------
-- LOCAIS
-- ---------------------------------------------------------------------------
INSERT INTO locations (codigo, nome, cidade, uf, tipo) VALUES
  ('SPO-01', 'Sede Paulista',            'Sao Paulo',      'SP', 'escritorio'),
  ('SPO-02', 'Datacenter Barueri',       'Barueri',        'SP', 'datacenter'),
  ('RIO-01', 'Filial Rio de Janeiro',    'Rio de Janeiro', 'RJ', 'filial'),
  ('BHZ-01', 'Filial Belo Horizonte',    'Belo Horizonte', 'MG', 'filial'),
  ('POA-01', 'Filial Porto Alegre',      'Porto Alegre',   'RS', 'filial'),
  ('REC-01', 'Hub Recife',               'Recife',         'PE', 'escritorio');

-- ---------------------------------------------------------------------------
-- DEPARTAMENTOS
-- ---------------------------------------------------------------------------
INSERT INTO departments (codigo, nome, centro_custo, location_id, orcamento_mensal)
SELECT v.codigo, v.nome, v.centro_custo, l.location_id, v.orcamento::numeric
FROM (VALUES
  ('INFRA', 'Infraestrutura de TI', 'CC-1001', 'SPO-02', 180000.00),
  ('SUPOR', 'Suporte ao Usuario',   'CC-1002', 'SPO-01', 95000.00),
  ('SEGUR', 'Seguranca da Informacao', 'CC-1003', 'SPO-01', 130000.00),
  ('DESEN', 'Desenvolvimento',      'CC-1004', 'RIO-01', 210000.00),
  ('FINAN', 'Financeiro',           'CC-2001', 'SPO-01', 88000.00),
  ('RHUMA', 'Recursos Humanos',     'CC-2002', 'BHZ-01', 62000.00),
  ('COMER', 'Comercial',            'CC-3001', 'POA-01', 150000.00)
) AS v(codigo, nome, centro_custo, loc, orcamento)
JOIN locations l ON l.codigo = v.loc;

-- ---------------------------------------------------------------------------
-- COLABORADORES (26)
-- gestor_id e preenchido em um segundo passo (auto-relacionamento).
-- ---------------------------------------------------------------------------
INSERT INTO employees (matricula, nome, sobrenome, email, cargo, department_id,
                       location_id, data_admissao, data_desligamento, salario, ativo)
SELECT v.matricula, v.nome, v.sobrenome, v.email, v.cargo,
       d.department_id, l.location_id,
       v.admissao::date, v.desligamento::date, v.salario::numeric, v.ativo
FROM (VALUES
  ('EMP-0001','Ricardo','Almeida','ricardo.almeida@empresa.com.br','Diretor de Tecnologia','INFRA','SPO-01','2016-02-01',NULL,32000.00,true),
  ('EMP-0002','Fernanda','Costa','fernanda.costa@empresa.com.br','Gerente de Infraestrutura','INFRA','SPO-02','2017-06-12',NULL,19500.00,true),
  ('EMP-0003','Marcos','Oliveira','marcos.oliveira@empresa.com.br','Analista de Infraestrutura Senior','INFRA','SPO-02','2018-03-05',NULL,13200.00,true),
  ('EMP-0004','Juliana','Ribeiro','juliana.ribeiro@empresa.com.br','Analista de Infraestrutura Pleno','INFRA','SPO-02','2020-09-14',NULL,9800.00,true),
  ('EMP-0005','Paulo','Henrique','paulo.henrique@empresa.com.br','Administrador de Banco de Dados','INFRA','SPO-02','2019-01-21',NULL,14500.00,true),
  ('EMP-0006','Camila','Nogueira','camila.nogueira@empresa.com.br','Analista de Redes','INFRA','SPO-02','2021-04-19',NULL,8700.00,true),
  ('EMP-0007','Bruno','Tavares','bruno.tavares@empresa.com.br','Coordenador de Suporte','SUPOR','SPO-01','2018-08-06',NULL,11200.00,true),
  ('EMP-0008','Larissa','Mendes','larissa.mendes@empresa.com.br','Analista de Suporte Senior','SUPOR','SPO-01','2019-11-11',NULL,7600.00,true),
  ('EMP-0009','Diego','Fontes','diego.fontes@empresa.com.br','Analista de Suporte Pleno','SUPOR','RIO-01','2021-02-15',NULL,6200.00,true),
  ('EMP-0010','Patricia','Lima','patricia.lima@empresa.com.br','Analista de Suporte Junior','SUPOR','BHZ-01','2023-01-09',NULL,4300.00,true),
  ('EMP-0011','Rafael','Moreira','rafael.moreira@empresa.com.br','Analista de Suporte Junior','SUPOR','REC-01','2023-07-03',NULL,4150.00,true),
  ('EMP-0012','Aline','Barbosa','aline.barbosa@empresa.com.br','Gerente de Seguranca','SEGUR','SPO-01','2019-05-20',NULL,21000.00,true),
  ('EMP-0013','Gustavo','Peixoto','gustavo.peixoto@empresa.com.br','Analista de Seguranca Senior','SEGUR','SPO-01','2020-10-05',NULL,15800.00,true),
  ('EMP-0014','Beatriz','Carvalho','beatriz.carvalho@empresa.com.br','Analista de Seguranca Pleno','SEGUR','SPO-01','2022-03-28',NULL,10400.00,true),
  ('EMP-0015','Thiago','Souza','thiago.souza@empresa.com.br','Gerente de Desenvolvimento','DESEN','RIO-01','2017-09-18',NULL,22500.00,true),
  ('EMP-0016','Mariana','Gomes','mariana.gomes@empresa.com.br','Engenheira de Software Senior','DESEN','RIO-01','2019-02-04',NULL,16900.00,true),
  ('EMP-0017','Felipe','Duarte','felipe.duarte@empresa.com.br','Engenheiro de Software Pleno','DESEN','RIO-01','2021-06-07',NULL,11800.00,true),
  ('EMP-0018','Carolina','Freitas','carolina.freitas@empresa.com.br','Engenheira de Dados','DESEN','SPO-01','2022-01-17',NULL,13400.00,true),
  ('EMP-0019','Leonardo','Pires','leonardo.pires@empresa.com.br','Engenheiro de Software Junior','DESEN','REC-01','2024-02-05',NULL,6800.00,true),
  ('EMP-0020','Sandra','Vasconcelos','sandra.vasconcelos@empresa.com.br','Gerente Financeira','FINAN','SPO-01','2016-11-28',NULL,18700.00,true),
  ('EMP-0021','Eduardo','Ramos','eduardo.ramos@empresa.com.br','Analista Financeiro','FINAN','SPO-01','2020-07-13',NULL,7900.00,true),
  ('EMP-0022','Viviane','Martins','viviane.martins@empresa.com.br','Gerente de RH','RHUMA','BHZ-01','2018-04-02',NULL,16200.00,true),
  ('EMP-0023','Anderson','Rocha','anderson.rocha@empresa.com.br','Analista de RH','RHUMA','BHZ-01','2022-08-22',NULL,6100.00,true),
  ('EMP-0024','Renata','Siqueira','renata.siqueira@empresa.com.br','Gerente Comercial','COMER','POA-01','2019-03-11',NULL,17400.00,true),
  ('EMP-0025','Vinicius','Braga','vinicius.braga@empresa.com.br','Executivo de Contas','COMER','POA-01','2021-10-25',NULL,8300.00,true),
  ('EMP-0026','Tatiane','Correia','tatiane.correia@empresa.com.br','Executiva de Contas','COMER','REC-01','2020-05-18','2025-11-28',8100.00,false)
) AS v(matricula, nome, sobrenome, email, cargo, dep, loc, admissao, desligamento, salario, ativo)
JOIN departments d ON d.codigo = v.dep
JOIN locations   l ON l.codigo = v.loc;

-- Hierarquia: liga cada colaborador ao seu gestor pela matricula.
UPDATE employees e
   SET gestor_id = g.employee_id
  FROM (VALUES
  ('EMP-0002','EMP-0001'),('EMP-0003','EMP-0002'),('EMP-0004','EMP-0002'),
  ('EMP-0005','EMP-0002'),('EMP-0006','EMP-0002'),('EMP-0007','EMP-0001'),
  ('EMP-0008','EMP-0007'),('EMP-0009','EMP-0007'),('EMP-0010','EMP-0008'),
  ('EMP-0011','EMP-0008'),('EMP-0012','EMP-0001'),('EMP-0013','EMP-0012'),
  ('EMP-0014','EMP-0013'),('EMP-0015','EMP-0001'),('EMP-0016','EMP-0015'),
  ('EMP-0017','EMP-0016'),('EMP-0018','EMP-0015'),('EMP-0019','EMP-0017'),
  ('EMP-0021','EMP-0020'),('EMP-0023','EMP-0022'),('EMP-0025','EMP-0024'),
  ('EMP-0026','EMP-0024')
  ) AS v(colaborador, gestor)
  JOIN employees g ON g.matricula = v.gestor
 WHERE e.matricula = v.colaborador;

-- ---------------------------------------------------------------------------
-- TIPOS DE ATIVO
-- ---------------------------------------------------------------------------
INSERT INTO asset_types (codigo, nome, categoria, vida_util_meses) VALUES
  ('NTB', 'Notebook',              'hardware',    48),
  ('DSK', 'Desktop',               'hardware',    60),
  ('MON', 'Monitor',               'perifericos', 72),
  ('CEL', 'Smartphone corporativo','hardware',    36),
  ('SRV', 'Servidor rack',         'servidor',   84),
  ('SWT', 'Switch de rede',        'rede',       84),
  ('FWL', 'Firewall',              'rede',       60),
  ('NBK', 'Nobreak',               'hardware',   60),
  ('IMP', 'Impressora multifuncional', 'perifericos', 60),
  ('LIC', 'Licenca de software',   'software',   12);

-- ---------------------------------------------------------------------------
-- ATIVOS (48)
-- ---------------------------------------------------------------------------
INSERT INTO assets (patrimonio, asset_type_id, fabricante, modelo, numero_serie,
                    status, criticidade, location_id, department_id, custodiante_id,
                    data_aquisicao, valor_aquisicao, garantia_ate)
SELECT v.patrimonio, t.asset_type_id, v.fabricante, v.modelo, v.serie,
       v.status, v.criticidade, l.location_id, d.department_id, c.employee_id,
       v.aquisicao::date, v.valor::numeric, v.garantia::date
FROM (VALUES
  ('AT-00001','NTB','Dell','Latitude 5440','DL5440-0001','em_uso','media','SPO-01','INFRA','EMP-0001','2023-03-10',7890.00,'2026-03-10'),
  ('AT-00002','NTB','Dell','Latitude 5440','DL5440-0002','em_uso','media','SPO-02','INFRA','EMP-0002','2023-03-10',7890.00,'2026-03-10'),
  ('AT-00003','NTB','Lenovo','ThinkPad T14','LT14-0003','em_uso','media','SPO-02','INFRA','EMP-0003','2022-08-22',8450.00,'2025-08-22'),
  ('AT-00004','NTB','Lenovo','ThinkPad T14','LT14-0004','em_uso','media','SPO-02','INFRA','EMP-0004','2022-08-22',8450.00,'2025-08-22'),
  ('AT-00005','NTB','Dell','Precision 3580','DP3580-0005','em_uso','alta','SPO-02','INFRA','EMP-0005','2024-01-15',12300.00,'2027-01-15'),
  ('AT-00006','NTB','Lenovo','ThinkPad E14','LE14-0006','em_uso','baixa','SPO-02','INFRA','EMP-0006','2023-11-03',5490.00,'2026-11-03'),
  ('AT-00007','NTB','Apple','MacBook Pro 14','MBP14-0007','em_uso','alta','SPO-01','SUPOR','EMP-0007','2024-05-20',18900.00,'2027-05-20'),
  ('AT-00008','NTB','Dell','Latitude 3540','DL3540-0008','em_uso','baixa','SPO-01','SUPOR','EMP-0008','2022-02-11',5200.00,'2025-02-11'),
  ('AT-00009','NTB','Dell','Latitude 3540','DL3540-0009','em_uso','baixa','RIO-01','SUPOR','EMP-0009','2022-02-11',5200.00,'2025-02-11'),
  ('AT-00010','NTB','Acer','TravelMate P2','ACP2-0010','em_uso','baixa','BHZ-01','SUPOR','EMP-0010','2023-01-30',3990.00,'2026-01-30'),
  ('AT-00011','NTB','Acer','TravelMate P2','ACP2-0011','em_uso','baixa','REC-01','SUPOR','EMP-0011','2023-07-10',3990.00,'2026-07-10'),
  ('AT-00012','NTB','Apple','MacBook Air M2','MBA-0012','em_uso','media','SPO-01','SEGUR','EMP-0012','2024-02-14',11200.00,'2027-02-14'),
  ('AT-00013','NTB','Lenovo','ThinkPad X1','LX1-0013','em_uso','alta','SPO-01','SEGUR','EMP-0013','2023-09-08',14800.00,'2026-09-08'),
  ('AT-00014','NTB','Lenovo','ThinkPad X1','LX1-0014','em_uso','alta','SPO-01','SEGUR','EMP-0014','2023-09-08',14800.00,'2026-09-08'),
  ('AT-00015','NTB','Apple','MacBook Pro 16','MBP16-0015','em_uso','alta','RIO-01','DESEN','EMP-0015','2024-06-01',24500.00,'2027-06-01'),
  ('AT-00016','NTB','Apple','MacBook Pro 14','MBP14-0016','em_uso','alta','RIO-01','DESEN','EMP-0016','2024-06-01',18900.00,'2027-06-01'),
  ('AT-00017','NTB','Dell','XPS 15','DX15-0017','em_uso','media','RIO-01','DESEN','EMP-0017','2023-04-25',13700.00,'2026-04-25'),
  ('AT-00018','NTB','Dell','XPS 15','DX15-0018','em_uso','media','SPO-01','DESEN','EMP-0018','2023-04-25',13700.00,'2026-04-25'),
  ('AT-00019','NTB','Lenovo','ThinkPad E14','LE14-0019','em_uso','baixa','REC-01','DESEN','EMP-0019','2024-02-19',5490.00,'2027-02-19'),
  ('AT-00020','NTB','Dell','Vostro 3520','DV3520-0020','em_uso','baixa','SPO-01','FINAN','EMP-0020','2022-12-05',4390.00,'2025-12-05'),
  ('AT-00021','NTB','Dell','Vostro 3520','DV3520-0021','em_uso','baixa','SPO-01','FINAN','EMP-0021','2022-12-05',4390.00,'2025-12-05'),
  ('AT-00022','NTB','HP','ProBook 450','HP450-0022','em_uso','baixa','BHZ-01','RHUMA','EMP-0022','2023-06-16',5150.00,'2026-06-16'),
  ('AT-00023','NTB','HP','ProBook 450','HP450-0023','em_uso','baixa','BHZ-01','RHUMA','EMP-0023','2023-06-16',5150.00,'2026-06-16'),
  ('AT-00024','NTB','HP','EliteBook 840','HP840-0024','em_uso','media','POA-01','COMER','EMP-0024','2024-03-12',9250.00,'2027-03-12'),
  ('AT-00025','NTB','HP','ProBook 450','HP450-0025','em_uso','baixa','POA-01','COMER','EMP-0025','2023-10-09',5150.00,'2026-10-09'),
  ('AT-00026','NTB','HP','ProBook 450','HP450-0026','estoque','baixa','REC-01','COMER',NULL,'2023-10-09',5150.00,'2026-10-09'),
  ('AT-00027','MON','Dell','U2723QE','DU27-0027','em_uso','baixa','SPO-01','DESEN','EMP-0016','2023-05-18',3450.00,'2026-05-18'),
  ('AT-00028','MON','Dell','U2723QE','DU27-0028','em_uso','baixa','RIO-01','DESEN','EMP-0017','2023-05-18',3450.00,'2026-05-18'),
  ('AT-00029','MON','LG','27UP650','LG27-0029','em_uso','baixa','SPO-02','INFRA','EMP-0003','2022-07-07',2190.00,'2025-07-07'),
  ('AT-00030','MON','LG','27UP650','LG27-0030','estoque','baixa','SPO-01','SUPOR',NULL,'2022-07-07',2190.00,'2025-07-07'),
  ('AT-00031','CEL','Samsung','Galaxy S23','SGS23-0031','em_uso','media','SPO-01','COMER','EMP-0024','2024-04-02',4890.00,'2026-04-02'),
  ('AT-00032','CEL','Samsung','Galaxy S23','SGS23-0032','em_uso','media','POA-01','COMER','EMP-0025','2024-04-02',4890.00,'2026-04-02'),
  ('AT-00033','CEL','Apple','iPhone 14','IP14-0033','em_uso','media','SPO-01','INFRA','EMP-0001','2023-12-11',6790.00,'2025-12-11'),
  ('AT-00034','CEL','Motorola','Edge 40','ME40-0034','estoque','baixa','SPO-01','SUPOR',NULL,'2024-08-15',2990.00,'2026-08-15'),
  ('AT-00035','SRV','Dell','PowerEdge R650','PER650-0035','em_uso','critica','SPO-02','INFRA','EMP-0002','2022-01-20',86500.00,'2027-01-20'),
  ('AT-00036','SRV','Dell','PowerEdge R650','PER650-0036','em_uso','critica','SPO-02','INFRA','EMP-0002','2022-01-20',86500.00,'2027-01-20'),
  ('AT-00037','SRV','HPE','ProLiant DL380','DL380-0037','em_uso','critica','SPO-02','INFRA','EMP-0005','2021-09-30',78400.00,'2026-09-30'),
  ('AT-00038','SRV','HPE','ProLiant DL360','DL360-0038','manutencao','alta','SPO-02','INFRA','EMP-0003','2020-11-12',64200.00,'2025-11-12'),
  ('AT-00039','SWT','Cisco','Catalyst 9200','C9200-0039','em_uso','critica','SPO-02','INFRA','EMP-0006','2022-05-04',32800.00,'2027-05-04'),
  ('AT-00040','SWT','Cisco','Catalyst 9200','C9200-0040','em_uso','critica','SPO-01','INFRA','EMP-0006','2022-05-04',32800.00,'2027-05-04'),
  ('AT-00041','SWT','Ubiquiti','UniFi Pro 24','UP24-0041','em_uso','alta','RIO-01','INFRA','EMP-0006','2023-02-27',6890.00,'2026-02-27'),
  ('AT-00042','SWT','Ubiquiti','UniFi Pro 24','UP24-0042','em_uso','alta','BHZ-01','INFRA',NULL,'2023-02-27',6890.00,'2026-02-27'),
  ('AT-00043','FWL','Fortinet','FortiGate 100F','FG100-0043','em_uso','critica','SPO-02','SEGUR','EMP-0013','2023-08-14',48900.00,'2026-08-14'),
  ('AT-00044','FWL','Fortinet','FortiGate 60F','FG60-0044','em_uso','alta','RIO-01','SEGUR','EMP-0014','2023-08-14',18600.00,'2026-08-14'),
  ('AT-00045','NBK','APC','Smart-UPS 3000','APC3K-0045','em_uso','critica','SPO-02','INFRA','EMP-0004','2021-06-18',14900.00,'2025-06-18'),
  ('AT-00046','IMP','Brother','MFC-L5902DW','BR5902-0046','em_uso','baixa','SPO-01','SUPOR','EMP-0008','2022-04-06',4700.00,'2025-04-06'),
  ('AT-00047','IMP','HP','LaserJet M428','HPM428-0047','descartado','baixa','BHZ-01','SUPOR',NULL,'2019-03-15',3200.00,'2022-03-15'),
  ('AT-00048','LIC','Microsoft','Microsoft 365 E3 (50 licencas)','M365-0048','em_uso','alta','SPO-01','INFRA','EMP-0002','2025-01-01',96000.00,'2026-01-01')
) AS v(patrimonio, tipo, fabricante, modelo, serie, status, criticidade, loc, dep, custodiante, aquisicao, valor, garantia)
JOIN asset_types t ON t.codigo = v.tipo
JOIN locations   l ON l.codigo = v.loc
LEFT JOIN departments d ON d.codigo = v.dep
LEFT JOIN employees   c ON c.matricula = v.custodiante;

-- ---------------------------------------------------------------------------
-- INCIDENTES (56)
-- Datas relativas a now() para que o lab tenha sempre dados "recentes".
-- h_abertura = horas atras em que o chamado foi aberto.
-- ---------------------------------------------------------------------------
INSERT INTO incidents (codigo, titulo, descricao, categoria, severidade, status,
                       asset_id, reportado_por, atribuido_para,
                       aberto_em, reconhecido_em, resolvido_em, fechado_em, causa_raiz)
SELECT
    v.codigo, v.titulo, v.descricao, v.categoria, v.severidade::smallint, v.status,
    a.asset_id, r.employee_id, t.employee_id,
    now() - (v.h_abertura || ' hours')::interval,
    CASE WHEN v.h_ack IS NULL THEN NULL
         ELSE now() - ((v.h_abertura - v.h_ack) || ' hours')::interval END,
    CASE WHEN v.h_fix IS NULL THEN NULL
         ELSE now() - ((v.h_abertura - v.h_fix) || ' hours')::interval END,
    CASE WHEN v.status = 'fechado' AND v.h_fix IS NOT NULL
         THEN now() - ((v.h_abertura - v.h_fix - 2) || ' hours')::interval END,
    v.causa_raiz
FROM (VALUES
  ('INC-000001','Servidor de arquivos indisponivel','Volume principal do file server nao responde.','infraestrutura',1,'fechado','AT-00035','EMP-0008','EMP-0003',720,0.5,3.5,'Falha em controladora RAID'),
  ('INC-000002','Lentidao no ERP','Usuarios relatam telas travando no modulo fiscal.','aplicacao',2,'fechado','AT-00036','EMP-0021','EMP-0005',700,1.0,6.0,'Query sem indice em tabela de notas'),
  ('INC-000003','Notebook nao liga','Equipamento nao inicia apos queda de energia.','hardware',3,'fechado','AT-00021','EMP-0021','EMP-0010',690,2.0,20.0,'Fonte queimada'),
  ('INC-000004','Wi-Fi instavel no 3o andar','Quedas frequentes de conexao.','rede',3,'fechado','AT-00040','EMP-0014','EMP-0006',660,1.5,18.0,'Canal com interferencia'),
  ('INC-000005','Tentativa de phishing reportada','Colaborador recebeu e-mail com anexo suspeito.','seguranca',2,'fechado',NULL,'EMP-0023','EMP-0013',640,0.3,5.0,'Campanha externa de phishing'),
  ('INC-000006','Impressora sem comunicacao','Fila de impressao travada em todas as estacoes.','hardware',4,'fechado','AT-00046','EMP-0008','EMP-0011',620,4.0,40.0,'Driver desatualizado'),
  ('INC-000007','Falha de backup noturno','Job de backup terminou com erro.','infraestrutura',2,'fechado','AT-00037','EMP-0005','EMP-0004',600,0.8,7.0,'Espaco insuficiente no destino'),
  ('INC-000008','Acesso negado ao compartilhamento','Grupo comercial perdeu acesso a pasta de propostas.','acesso',3,'fechado',NULL,'EMP-0025','EMP-0009',580,1.2,10.0,'Grupo removido em mudanca anterior'),
  ('INC-000009','VPN recusando conexoes','Usuarios remotos nao conseguem autenticar.','rede',1,'fechado','AT-00043','EMP-0009','EMP-0013',560,0.2,3.0,'Certificado do gateway expirado'),
  ('INC-000010','Monitor com linhas na tela','Defeito visual constante.','hardware',4,'fechado','AT-00029','EMP-0003','EMP-0010',540,6.0,60.0,'Painel com defeito de fabrica'),
  ('INC-000011','Banco de dados com lentidao','Consultas do relatorio gerencial excedendo timeout.','aplicacao',2,'fechado','AT-00036','EMP-0018','EMP-0005',520,0.5,9.0,'Estatisticas desatualizadas'),
  ('INC-000012','Switch da filial reiniciando','Equipamento reinicia sozinho varias vezes ao dia.','rede',2,'fechado','AT-00041','EMP-0009','EMP-0006',500,1.0,22.0,'Firmware com bug conhecido'),
  ('INC-000013','Conta bloqueada apos ferias','Colaborador nao consegue autenticar no dominio.','acesso',4,'fechado',NULL,'EMP-0023','EMP-0011',480,3.0,26.0,'Politica de inatividade'),
  ('INC-000014','Alerta de malware em estacao','Antivirus isolou arquivo suspeito.','seguranca',2,'fechado','AT-00022','EMP-0022','EMP-0014',460,0.4,4.0,'Download de fonte nao confiavel'),
  ('INC-000015','Nobreak em alarme','Bateria do nobreak sinalizando falha.','infraestrutura',2,'fechado','AT-00045','EMP-0004','EMP-0003',440,0.6,30.0,'Banco de baterias no fim da vida'),
  ('INC-000016','Teclado do notebook falhando','Teclas nao respondem intermitentemente.','hardware',4,'fechado','AT-00010','EMP-0010','EMP-0011',420,5.0,55.0,'Desgaste de uso'),
  ('INC-000017','Portal do cliente fora do ar','Aplicacao retornando erro 502.','aplicacao',1,'fechado','AT-00035','EMP-0024','EMP-0016',400,0.2,2.5,'Pool de conexoes esgotado'),
  ('INC-000018','Lentidao no acesso a internet','Navegacao lenta na filial de Porto Alegre.','rede',3,'fechado',NULL,'EMP-0025','EMP-0006',380,2.0,16.0,'Link saturado por backup diurno'),
  ('INC-000019','Erro ao emitir nota fiscal','Integracao com a SEFAZ retornando timeout.','aplicacao',2,'fechado',NULL,'EMP-0021','EMP-0017',360,1.0,8.0,'Indisponibilidade do servico externo'),
  ('INC-000020','Solicitacao de acesso ao BI','Novo analista sem permissao no dashboard.','acesso',4,'fechado',NULL,'EMP-0019','EMP-0018',340,4.0,30.0,'Provisionamento manual pendente'),
  ('INC-000021','Servidor de aplicacao com CPU em 100%','Consumo anormal de CPU.','infraestrutura',1,'fechado','AT-00037','EMP-0016','EMP-0004',320,0.3,3.2,'Processo em loop apos deploy'),
  ('INC-000022','Firewall bloqueando integracao','Regras novas derrubaram trafego legitimo.','seguranca',2,'fechado','AT-00044','EMP-0017','EMP-0013',300,0.5,5.5,'Regra criada sem homologacao'),
  ('INC-000023','Smartphone corporativo extraviado','Aparelho perdido em viagem.','seguranca',2,'fechado','AT-00032','EMP-0025','EMP-0014',280,0.4,6.0,'Perda fisica; wipe remoto aplicado'),
  ('INC-000024','Estacao sem acesso a impressora de rede','Somente um usuario afetado.','hardware',4,'fechado','AT-00046','EMP-0020','EMP-0010',260,6.0,48.0,'Porta USB defeituosa no hub'),
  ('INC-000025','Falha no sincronismo de diretorio','Usuarios novos nao aparecem no sistema.','infraestrutura',3,'fechado',NULL,'EMP-0022','EMP-0004',240,2.0,20.0,'Servico de sincronismo parado'),
  ('INC-000026','Certificado SSL proximo do vencimento','Alerta preventivo do monitoramento.','seguranca',3,'fechado',NULL,'EMP-0013','EMP-0013',220,1.0,12.0,'Renovacao nao automatizada'),
  ('INC-000027','Disco cheio no servidor de log','Particao /var com 98% de uso.','infraestrutura',2,'fechado','AT-00038','EMP-0003','EMP-0004',200,0.5,4.0,'Rotacao de log desabilitada'),
  ('INC-000028','Aplicativo mobile travando','Clientes relatam crash ao abrir pedidos.','aplicacao',2,'fechado',NULL,'EMP-0024','EMP-0017',180,0.6,11.0,'Bug em versao publicada'),
  ('INC-000029','Sem acesso ao sistema de RH','Erro de autenticacao para todo o time de RH.','acesso',2,'fechado',NULL,'EMP-0022','EMP-0009',160,0.8,7.5,'Expiracao de conta de servico'),
  ('INC-000030','Ruido e superaquecimento no rack','Temperatura acima do limite no datacenter.','infraestrutura',1,'fechado','AT-00035','EMP-0002','EMP-0003',150,0.2,2.0,'Falha no ar-condicionado de precisao'),
  ('INC-000031','Link principal indisponivel','Queda total do link da sede.','rede',1,'fechado','AT-00040','EMP-0007','EMP-0006',140,0.2,3.8,'Rompimento de fibra na operadora'),
  ('INC-000032','Erro ao anexar documento','Upload falha para arquivos acima de 10MB.','aplicacao',3,'fechado',NULL,'EMP-0021','EMP-0019',130,2.5,26.0,'Limite de payload no proxy'),
  ('INC-000033','Notebook com tela azul recorrente','Reinicios inesperados varias vezes ao dia.','hardware',3,'fechado','AT-00008','EMP-0008','EMP-0011',120,3.0,28.0,'Memoria RAM defeituosa'),
  ('INC-000034','Bloqueio indevido de site corporativo','Proxy classificou portal do parceiro como risco.','seguranca',4,'fechado',NULL,'EMP-0025','EMP-0014',110,5.0,44.0,'Categorizacao incorreta do filtro'),
  ('INC-000035','Falha ao restaurar backup de teste','Restore de homologacao abortou na metade.','infraestrutura',2,'fechado','AT-00037','EMP-0005','EMP-0005',100,0.7,9.0,'Arquivo de backup corrompido'),
  ('INC-000036','Conta de e-mail com envio suspeito','Volume anormal de mensagens enviadas.','seguranca',1,'fechado',NULL,'EMP-0012','EMP-0013',96,0.2,2.8,'Credencial comprometida'),
  ('INC-000037','Lentidao ao abrir planilhas na rede','Arquivos grandes demoram para abrir.','infraestrutura',4,'fechado','AT-00036','EMP-0020','EMP-0010',90,6.0,50.0,'Latencia de rede em horario de pico'),
  ('INC-000038','Erro 500 no modulo de relatorios','Falha ao gerar relatorio consolidado.','aplicacao',2,'fechado',NULL,'EMP-0020','EMP-0016',84,0.9,10.0,'Divisao por zero em periodo sem dados'),
  ('INC-000039','Camera de seguranca offline','Equipamento da recepcao sem imagem.','rede',4,'fechado',NULL,'EMP-0007','EMP-0011',78,4.0,36.0,'PoE desligado apos manutencao'),
  ('INC-000040','Solicitacao de reset de senha','Usuario esqueceu a senha do dominio.','acesso',4,'fechado',NULL,'EMP-0023','EMP-0010',72,1.0,3.0,'Procedimento padrao de reset'),
  ('INC-000041','Alerta de intrusao no firewall','Multiplas tentativas de acesso bloqueadas.','seguranca',2,'resolvido','AT-00043','EMP-0013','EMP-0014',66,0.3,5.0,'Varredura automatizada externa'),
  ('INC-000042','Servidor de homologacao fora do ar','Ambiente de teste indisponivel para o time.','infraestrutura',3,'resolvido','AT-00038','EMP-0017','EMP-0004',60,1.5,14.0,'Servico nao subiu apos reboot'),
  ('INC-000043','Falha na integracao de pagamentos','Webhook do gateway sem resposta.','aplicacao',1,'resolvido',NULL,'EMP-0016','EMP-0016',54,0.2,3.0,'Endpoint alterado pelo fornecedor'),
  ('INC-000044','Monitor sem sinal apos troca de cabo','Somente uma estacao afetada.','hardware',4,'resolvido','AT-00027','EMP-0016','EMP-0011',48,5.0,24.0,'Cabo DisplayPort defeituoso'),
  ('INC-000045','Impressora atolando papel','Atolamentos recorrentes no setor financeiro.','hardware',4,'resolvido','AT-00046','EMP-0021','EMP-0010',44,4.0,22.0,'Rolo de tracao gasto'),
  ('INC-000046','Erro de permissao no repositorio Git','Desenvolvedor sem acesso de push.','acesso',3,'resolvido',NULL,'EMP-0019','EMP-0018',40,2.0,12.0,'Time do repositorio nao atribuido'),
  ('INC-000047','Servidor com atualizacao pendente','Patches de seguranca nao aplicados.','seguranca',3,'resolvido','AT-00036','EMP-0013','EMP-0003',36,1.0,20.0,'Janela de manutencao nao executada'),
  ('INC-000048','Telefonia IP com eco','Ligacoes com qualidade ruim.','rede',3,'resolvido',NULL,'EMP-0024','EMP-0006',30,2.0,15.0,'QoS nao configurado no novo link'),
  ('INC-000049','Falha no login do portal de RH','Usuarios recebem erro intermitente.','aplicacao',2,'em_andamento',NULL,'EMP-0022','EMP-0017',26,0.5,NULL,NULL),
  ('INC-000050','Alerta de temperatura no rack 2','Sensor indicando 31 graus.','infraestrutura',2,'em_andamento','AT-00039','EMP-0002','EMP-0004',20,0.4,NULL,NULL),
  ('INC-000051','Lentidao na VPN','Usuarios remotos com baixa velocidade.','rede',3,'em_andamento','AT-00044','EMP-0009','EMP-0006',16,1.0,NULL,NULL),
  ('INC-000052','Erro ao gerar boleto','Modulo financeiro retorna erro ao emitir.','aplicacao',2,'aguardando_terceiro',NULL,'EMP-0021','EMP-0017',12,0.6,NULL,NULL),
  ('INC-000053','Notebook novo sem imagem corporativa','Equipamento entregue sem softwares padrao.','hardware',4,'aberto','AT-00026','EMP-0025','EMP-0011',10,NULL,NULL,NULL),
  ('INC-000054','Suspeita de acesso indevido','Login fora do horario comercial detectado.','seguranca',1,'em_andamento',NULL,'EMP-0012','EMP-0013',8,0.2,NULL,NULL),
  ('INC-000055','Solicitacao de acesso a pasta fiscal','Novo analista precisa de permissao.','acesso',4,'aberto',NULL,'EMP-0020','EMP-0010',6,NULL,NULL,NULL),
  ('INC-000056','Switch da filial BHZ inacessivel','Sem gerencia remota do equipamento.','rede',2,'aberto','AT-00042','EMP-0010','EMP-0006',3,NULL,NULL,NULL)
) AS v(codigo, titulo, descricao, categoria, severidade, status, patrimonio,
       reporter, assignee, h_abertura, h_ack, h_fix, causa_raiz)
LEFT JOIN assets    a ON a.patrimonio = v.patrimonio
JOIN      employees r ON r.matricula  = v.reporter
LEFT JOIN employees t ON t.matricula  = v.assignee;

-- Alinha a sequencia de codigos com o maior codigo ja carregado,
-- para que fn_next_incident_code() nao colida com o seed.
SELECT setval('seq_incident_codigo',
              (SELECT max(replace(codigo, 'INC-', '')::bigint) FROM incidents));

-- ---------------------------------------------------------------------------
-- MUDANCAS (18)
-- ---------------------------------------------------------------------------
INSERT INTO changes (codigo, titulo, descricao, tipo, risco, status, asset_id,
                     incident_id, solicitante_id, aprovador_id,
                     janela_inicio, janela_fim, executado_em, sucesso)
SELECT
    v.codigo, v.titulo, v.descricao, v.tipo, v.risco, v.status,
    a.asset_id, i.incident_id, s.employee_id, ap.employee_id,
    now() - (v.d_inicio || ' days')::interval,
    now() - (v.d_inicio || ' days')::interval + (v.duracao_h || ' hours')::interval,
    CASE WHEN v.status = 'executada'
         THEN now() - (v.d_inicio || ' days')::interval + (v.duracao_h || ' hours')::interval END,
    CASE WHEN v.status = 'executada' THEN v.sucesso END
FROM (VALUES
  ('CHG-000001','Troca de controladora RAID do file server','Substituicao de hardware apos falha critica.','emergencial','alto','executada','AT-00035','INC-000001','EMP-0003','EMP-0002',29,4,true),
  ('CHG-000002','Criacao de indice na tabela de notas fiscais','Correcao definitiva da lentidao do ERP.','normal','medio','executada','AT-00036','INC-000002','EMP-0005','EMP-0002',28,2,true),
  ('CHG-000003','Renovacao do certificado do gateway VPN','Evitar nova indisponibilidade de acesso remoto.','emergencial','alto','executada','AT-00043','INC-000009','EMP-0013','EMP-0012',23,3,true),
  ('CHG-000004','Ampliacao do volume de backup','Adicao de 4TB ao storage de backup.','normal','medio','executada','AT-00037','INC-000007','EMP-0004','EMP-0002',24,6,true),
  ('CHG-000005','Atualizacao de firmware do switch RIO','Correcao de bug de reinicializacao.','normal','medio','executada','AT-00041','INC-000012','EMP-0006','EMP-0002',20,3,true),
  ('CHG-000006','Substituicao do banco de baterias do nobreak','Manutencao preventiva do datacenter.','normal','alto','executada','AT-00045','INC-000015','EMP-0003','EMP-0002',18,5,true),
  ('CHG-000007','Ajuste do pool de conexoes do portal','Aumento do limite e timeout de conexoes.','emergencial','alto','executada','AT-00035','INC-000017','EMP-0016','EMP-0015',16,2,true),
  ('CHG-000008','Reagendamento do backup diurno','Mover janela para reduzir saturacao do link.','padrao','baixo','executada',NULL,'INC-000018','EMP-0006','EMP-0002',15,1,true),
  ('CHG-000009','Revisao das regras do firewall da filial','Liberar trafego legitimo bloqueado.','normal','alto','executada','AT-00044','INC-000022','EMP-0013','EMP-0012',12,3,true),
  ('CHG-000010','Habilitar rotacao de log no servidor','Evitar novo enchimento da particao /var.','padrao','baixo','executada','AT-00038','INC-000027','EMP-0004','EMP-0002',8,1,true),
  ('CHG-000011','Rollback da versao do app mobile','Reverter build com crash em producao.','emergencial','alto','executada',NULL,'INC-000028','EMP-0017','EMP-0015',7,2,false),
  ('CHG-000012','Troca de memoria RAM do notebook AT-00008','Correcao de telas azuis recorrentes.','normal','baixo','executada','AT-00008','INC-000033','EMP-0011','EMP-0007',5,2,true),
  ('CHG-000013','Automatizar renovacao de certificados','Implantar ACME para certificados internos.','normal','medio','agendada',NULL,'INC-000026','EMP-0013','EMP-0012',-3,4,NULL),
  ('CHG-000014','Aplicar patches de seguranca nos servidores','Janela mensal de atualizacao.','normal','alto','aprovada','AT-00036','INC-000047','EMP-0003','EMP-0002',-5,6,NULL),
  ('CHG-000015','Configurar QoS para telefonia IP','Priorizar trafego de voz no novo link.','normal','medio','aprovacao',NULL,'INC-000048','EMP-0006','EMP-0002',-7,3,NULL),
  ('CHG-000016','Upgrade de memoria do servidor DL380','Ampliar capacidade para novas VMs.','normal','medio','aprovacao','AT-00037',NULL,'EMP-0004','EMP-0002',-10,5,NULL),
  ('CHG-000017','Migracao do storage de homologacao','Mover ambiente de teste para novo volume.','normal','alto','rascunho','AT-00038',NULL,'EMP-0005','EMP-0002',-14,8,NULL),
  ('CHG-000018','Desativacao de impressora legada','Retirada do parque do equipamento AT-00047.','padrao','baixo','rejeitada','AT-00047',NULL,'EMP-0011','EMP-0007',-2,2,NULL)
) AS v(codigo, titulo, descricao, tipo, risco, status, patrimonio, inc,
       solicitante, aprovador, d_inicio, duracao_h, sucesso)
LEFT JOIN assets    a  ON a.patrimonio = v.patrimonio
LEFT JOIN incidents i  ON i.codigo     = v.inc
JOIN      employees s  ON s.matricula  = v.solicitante
LEFT JOIN employees ap ON ap.matricula = v.aprovador;

SELECT setval('seq_change_codigo',
              (SELECT max(replace(codigo, 'CHG-', '')::bigint) FROM changes));

COMMIT;

-- ---------------------------------------------------------------------------
-- Pos-carga: estatisticas e dashboards.
-- ---------------------------------------------------------------------------
ANALYZE;
SELECT fn_refresh_dashboards();

-- Conferencia rapida da carga.
SELECT 'locations'   AS tabela, count(*) FROM locations
UNION ALL SELECT 'departments', count(*) FROM departments
UNION ALL SELECT 'employees',   count(*) FROM employees
UNION ALL SELECT 'asset_types', count(*) FROM asset_types
UNION ALL SELECT 'assets',      count(*) FROM assets
UNION ALL SELECT 'incidents',   count(*) FROM incidents
UNION ALL SELECT 'changes',     count(*) FROM changes
UNION ALL SELECT 'audit_log',   count(*) FROM audit_log
ORDER BY 1;
