# RESCATA

Aplicación web de **RESCATA**, banco de alimentos no perecibles. Proyecto de Base de Datos 2 (UNMSM FISI, 2026-II, docente Juan Tapia).

Integrantes: Augusto Nicolás Cerna Sifuentes, Jeremy Alexander Duran Obeso, Josué Martines Cancho, Pedro Fernando Yanyachi Perez, Rony Smith Grijalva de la Cruz.

La aplicación se arma sobre los scripts de la base de datos del proyecto (1 al 5 oficiales, 6 al 10 de la extensión PL/SQL). Entras como **administrador**, **organización** o **donante**, haces pruebas (pedir una donación, publicar una oferta, programar un recojo, emitir un comprobante) y el panel **Detrás de escena** muestra qué procedimiento, función, trigger o vista de los scripts se ejecuta, con su código.

## Estructura

```
backend/            servidor Python (solo librería estándar) y procedimientos
  server.py           API JSON + archivos del frontend
  engine.py           procedimientos del script 8 y 9 (sp_registrar_solicitud, sp_asignar_automatico, ...)
  db.py               crea la base desde los scripts
frontend/           página (HTML, CSS, JS) que consume la API
database/
  oficial/            scripts 1-5 en Oracle 21c (el zip del proyecto, sin modificar)
  extension/          scripts 6-10 en Oracle 21c (PL/SQL, funciones, procedimientos, cursores, pruebas)
  sqlite/             los mismos objetos en SQLite para que la app corra sin instalar Oracle
    schema.sql          tablas, llaves, CHECK RN-01..03 (generado desde 1.CreaTablas.sql)
    views.sql           vistas del script 4
    triggers.sql        reglas RN-04 a RN-18 del script 3
tools/build_sqlite.py  regenera schema.sql a partir de database/oficial
tests/              pruebas de las reglas (python -m unittest discover tests)
data/               aquí se crea rescata.db la primera vez
```

## Cómo se conectan las piezas

| Pieza | Qué hace |
|---|---|
| `2.LlenaTablas.sql` | La primera vez que arranca, `db.py` carga sus datos (6 775 filas). Las fechas relativas a `SYSDATE` se calculan con el día de hoy. |
| `3.PoneReglas.sql` | Las reglas viven en la base como triggers y CHECK. Si una acción las viola, la base responde `ORA-200xx` y la transacción se deshace. |
| `4.CreaVistas.sql` | El saldo de cada lote (`v_saldo_linea`) y el catálogo (`v_lotes_disponibles`) salen de las vistas. |
| `8.Procedimientos.sql`, `9.Cursores.sql` | `engine.py` repite sus pasos en el mismo orden: registrar solicitud, asignar por FEFO con cursor y SAVEPOINT, cambiar estado, emitir comprobante, registrar despacho, cerrar ofertas vencidas. |
| `5.ConsultasJoin.sql` | La sección Reportes ejecuta las 10 consultas sobre la base viva. |

## Ejecutar en local

Necesitas Python 3.9 o superior. No hay que instalar nada más.

- Windows: doble clic en `run.bat`
- Mac/Linux: `./run.sh`
- O a mano: `python backend/server.py`

Abre http://localhost:8000. El botón **Restablecer datos** vuelve a crear la base desde los scripts.

## Qué probar

1. Rol **Organización** > Pedir donación > elige un alimento y pide con `sp_asignar_automatico`. Mira a la derecha los triggers RN-07 a RN-11 y RN-18.
2. Rol **Administrador** > Solicitudes > abre la solicitud > cambia el estado a ENTREGADA > emite el comprobante. Con la solicitud PENDIENTE, RN-16 lo rechaza.
3. Programa un recojo con un vehículo de otra organización: RN-13 deshace la transacción.
4. Rol **Administrador** > Directorio > suspende una organización y vuelve a pedir con ella: RN-07.
5. Rol **Donante** > publica una oferta con cantidad 0 (ORA-02290) o con fecha vencida (RN-06).
6. **Reglas de negocio** muestra cuántas veces se cumplió o rechazó cada regla; **Bitácora**, cada transacción.

## Desplegar para tener un enlace público

El proyecto trae `Dockerfile` y `render.yaml`. En Render: New > Blueprint > elegir el repositorio de GitHub. Otros servicios que acepten Docker funcionan igual (Railway, Fly.io).
Nota: en un plan gratuito el disco se borra al reiniciar, así que la base vuelve a su estado inicial; para este proyecto de curso es lo esperado.

## Alcance

- La base que corre la aplicación es **SQLite**, con los mismos tablas, vistas y triggers de los scripts traducidos al dialecto de SQLite. Los scripts de `database/oficial` y `database/extension` son los que se ejecutan en Oracle 21c.
- Los procedimientos del script 8 y 9 están implementados en Python (`engine.py`) porque SQLite no tiene PL/SQL. Siguen los mismos pasos y códigos de error.
- RN-11 (saldo) cuenta todos los estados menos `ANULADA`, mientras que las vistas también excluyen `CANCELADA%`. Es una diferencia del zip original y se mantiene tal cual.
- Publicar una oferta usa INSERT directos, porque los scripts no tienen un procedimiento para eso.
