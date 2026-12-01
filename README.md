# ДЗ-1. ETL каталога землетрясений USGS в PostgreSQL

## Источник

[USGS Earthquake Catalog](https://earthquake.usgs.gov/fdsnws/event/1/) — публичный REST API Геологической службы США. Ноутбук выгружает землетрясения магнитудой от 5 по всему миру за январь 2025 года по UTC. На контрольном запуске выборка содержит 152 события. USGS может уточнять исторические записи, поэтому объём выборки со временем может измениться.

Выбрал этот источник, потому что он доступен без ключа и позволяет потренироваться в пагинации и преобразовании вложенного GeoJSON. Фиксированный исторический интервал упрощает повторную проверку.

[Пример GET-запроса к endpoint `/fdsnws/event/1/query`](https://earthquake.usgs.gov/fdsnws/event/1/query?format=geojson&starttime=2025-01-01T00%3A00%3A00&endtime=2025-01-31T23%3A59%3A59.999&minmagnitude=5&eventtype=earthquake&orderby=time-asc&limit=1&offset=1). Ответ — объект GeoJSON `FeatureCollection`, каждая запись находится в массиве `features`. Ноутбук запрашивает по 50 событий, начиная с `offset=1`.

## Схема данных

Целевая таблица — `stg.earthquakes`.

| Поле GeoJSON | Тип в API | Поле PostgreSQL | Тип и ограничение |
| --- | --- | --- | --- |
| `id` | строка | `event_id` | `text PRIMARY KEY` |
| `properties.time` | целое, миллисекунды Unix | `occurred_at` | `timestamptz NOT NULL` |
| `properties.mag` | число | `magnitude` | `double precision NOT NULL` |
| `properties.place` | строка или `null` | `place` | `text`, допускает `NULL` |
| `geometry.coordinates[0]` | число, градусы | `longitude` | `double precision NOT NULL`, от −180 до 180 |
| `geometry.coordinates[1]` | число, градусы | `latitude` | `double precision NOT NULL`, от −90 до 90 |
| `geometry.coordinates[2]` | число, километры | `depth_km` | `double precision NOT NULL` |

Пример события из массива `features` с полями, которые использует ETL.

```json
{
  "type": "Feature",
  "id": "us6000pgsd",
  "properties": {
    "time": 1735706358208,
    "mag": 5.5,
    "place": "153 km S of Isangel, Vanuatu"
  },
  "geometry": {
    "type": "Point",
    "coordinates": [
      169.3819,
      -20.9273,
      22
    ]
  }
}
```

## Архитектура

```mermaid
flowchart LR
    A["USGS REST API"] -->|"GET, GeoJSON, страницы по 50"| B["Jupyter Notebook"]
    B -->|"INSERT ON CONFLICT DO NOTHING"| C["PostgreSQL 16 · stg.earthquakes"]
    C -->|"COUNT(*) и первые 5 строк"| B
```

Ноутбук логирует объём каждой страницы, повторяет HTTP-запросы при временных сбоях и начинает транзакцию после успешной выгрузки и преобразования. Первичный ключ `event_id` защищает от дублей при повторном запуске.

## Запуск

Понадобятся Python 3.11 или новее, Docker с Compose v2 и доступ к API USGS. В команде клонирования подставьте URL опубликованного репозитория.

```bash
git clone "https://github.com/takumi19/de-hw.git" de-hw
cd de-hw
cp .env.example .env
docker compose up -d --wait
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
python -m jupyterlab
```

Откройте `notebooks/etl.ipynb` и выберите **Run All Cells**. Последняя ячейка выполнит `SELECT COUNT(*)` и покажет первые пять событий. Скрипт `init/init.sql` создаёт таблицу на пустом томе при первом запуске PostgreSQL.

Чтобы выполнить проверку из терминала:

```bash
docker compose exec -T postgres sh -c \
  'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT COUNT(*) FROM stg.earthquakes;"'
```

Повторно запустите все ячейки. Если каталог за выбранный период не изменился, лог загрузки покажет ноль вставок, а число строк останется прежним. Для остановки контейнера с сохранением данных используйте `docker compose down`.

## Результат

При проверке с postgres 16 первый прогон вставил 152 строки. Повторный прогон вставил 0 строк, а `SELECT COUNT(*)` снова вернул 152.

![Вывод последней ячейки: число строк и первые пять событий](result.png)

## Что можно улучшить

- Загружать изменения каталога по `updatedafter` и обновлять уточнённые события через `ON CONFLICT DO UPDATE`.
- Добавить контроль полноты выгрузки через endpoint `/count` и сохранять метрики каждого запуска.