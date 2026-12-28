# Лабораторная работа: eBPF → Prometheus → Grafana

Мониторинг системных вызовов Linux с помощью eBPF. Сбор выполняется
на хосте, хранение и визуализация — в Docker. Используется Prometheus и HTTP-экспортёр на Python/BCC с библиотекой prometheus_client.

## Архитектура

```mermaid
flowchart LR
  subgraph Host["Linux: хост"]
    A["Tracepoints ядра: execve, openat"] --> B["eBPF BPF_ARRAY"]
    B --> C["Python/BCC exporter :9435"]
  end
  subgraph Docker["Docker Compose"]
    D["Prometheus :9090"] --> E["Grafana :3000"]
  end
  C -->|"HTTP GET /metrics каждые 5 с"| D
```

Контейнеры работают с `network_mode: host`,
поэтому используют сетевой стек хоста. Все три сервиса слушают только
`127.0.0.1`. Программа eBPF и экспортёр работают вне Docker;
Prometheus и Grafana — внутри контейнеров.

Проверка окружения:

```bash
cat /etc/os-release
uname -r
docker compose version
docker info
```

## Запуск

В корне репозитория:

```bash
chmod +x scripts/*.sh
./scripts/setup.sh
./scripts/start.sh
```

Последний скрипт запускает контейнеры в фоне и экспортёр на хосте
в текущем терминале с правами root (требуются для загрузки eBPF).
Оставьте этот терминал открытым.

В **другом терминале**, в той же папке:

```bash
./scripts/check.sh
./scripts/load.sh 30
```

Проверку можно выполнять повторно. Дождитесь 10–15 секунд для первых
значений rate; при отсутствии Grafana сразу после запуска повторите проверку
через несколько секунд.

## Проверка и демонстрация

* Экспортёр: http://localhost:9435/metrics
* Prometheus: http://localhost:9090/targets — job `ebpf` должен быть UP.
* Grafana: http://localhost:3000 (первый вход admin / admin; смените пароль).
* Готовый дашборд: http://localhost:3000/d/ebpf-syscalls/ — также доступен
  в папке **eBPF Lab**. Источник данных и дашборд настраиваются автоматически.

```bash
curl -s http://127.0.0.1:9435/metrics
```

Формат eBPF-метрик (значения зависят от активности системы):

```text
# HELP ebpf_syscalls_total Number of Linux syscall entry events since exporter start
# TYPE ebpf_syscalls_total counter
ebpf_syscalls_total{syscall="execve"} 123.0
ebpf_syscalls_total{syscall="openat"} 456.0
```

Значения выше — только пример, экспортёр никогда не подставляет их.

| Запрос PromQL | Назначение |
|---|---|
| `ebpf_syscalls_total{syscall="execve"}` | Входы в execve |
| `ebpf_syscalls_total{syscall="openat"}` | Входы в openat |
| `rate(ebpf_syscalls_total[1m])` | Средняя частота, событий/с |
| `increase(ebpf_syscalls_total[1m])` | Оценка прироста за минуту |
| `up{job="ebpf"}` | 1 — успешный опрос, 0 — ошибка |

## Как устроен сбор

1. BCC компилирует `exporter/syscalls.c` и загружает его в ядро.
2. eBPF-программы присоединяются к `syscalls:sys_enter_execve` и
   `syscalls:sys_enter_openat`. Каждый вход атомарно увеличивает свой
   64-битный счётчик в карте `BPF_ARRAY`.
3. Python читает два значения непосредственно из карты при HTTP-опросе
   и формирует метрику Counter с лейблом syscall.
4. Prometheus собирает её с интервалом 5 секунд и сохраняет в TSDB.
5. Grafana запрашивает данные из Prometheus и отображает накопленные
   значения, скорости, прирост и состояние экспортёра.

Считаются попытки системных вызовов, включая неуспешные; execveat и
другие системные вызовы не учитываются. Сбор охватывает ядро хоста, в том
числе активность контейнеров. Аргументы вызовов, пути файлов и PID не
собираются. После перезапуска экспортёра карта создаётся заново и
счётчики обнуляются. PromQL rate/increase учитывают сброс counter.

## Остановка

Нажмите Ctrl+C в терминале со скриптом start.sh, затем:

```bash
./scripts/stop.sh
```

Данные в Docker volumes сохраняются. Чтобы удалить и историю метрик, и
данные Grafana (необратимо), выполните из корня:

```bash
docker compose down -v
```