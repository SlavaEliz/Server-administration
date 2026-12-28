# Резервное копирование через FTP

`backup.sh` архивирует указанный каталог, вычисляет диапазон IPv4 по маске и проверяет адреса по возрастанию. Он завершает работу после первой успешной загрузки архива. Cron и пользовательский таймер systemd запускают тот же скрипт.

## Схема стенда

ClientFTP - 192.168.56.17/29 - backup.sh, cron и systemd
ServerFTP - 192.168.56.19/29 - FTP на TCP-порту 2121, хранение копий в /var/lib/ftp-backup

Узнайте IPv4 обеих машин командой `ip -br -4 addr`. Если адреса отличаются от примера, подставьте их в конфигурацию сервера, имя и содержимое файла с учётными данными, ручные вызовы, crontab и `client/ftp-backup.service`. Команды установки рассчитаны на Debian и Ubuntu с systemd. Административные команды выполняйте через `sudo` или в сеансе `root` без `sudo`.

## ServerFTP

Для запуска установите сервер из этого репозитория.

```bash
sudo apt update
sudo apt install python3-pyftpdlib
sudo install -Dm644 server/ftp_server.py /usr/local/lib/ftp-backup/ftp_server.py
sudo install -Dm644 server/ftp-server.service /etc/systemd/system/ftp-server.service
sudo install -Dm600 server/server.env.example /etc/ftp-backup/server.env
sudoedit /etc/ftp-backup/server.env
```

В `server.env` задайте адрес учебного интерфейса, порт и имя учётной записи FTP. Сохраните отдельный учебный пароль из букв, цифр или дефисов через скрытый ввод Bash.

```bash
(
    sudo install -m600 /dev/null /etc/ftp-backup/ftp-password
    read -rsp 'FTP password: ' ftp_password
    printf '\n'
    printf '%s\n' "$ftp_password" | sudo tee /etc/ftp-backup/ftp-password >/dev/null
)
sudo systemctl daemon-reload
sudo systemctl enable --now ftp-server.service
sudo systemctl is-active ftp-server.service
```

При наличии межсетевого экрана разрешите от ClientFTP контрольный TCP-порт 2121 и пассивные TCP-порты 30000–30010. FTP передаёт пароль и данные открытым текстом. Используйте изолированный лабораторный сегмент и отдельные учётные данные.

## ClientFTP

Установите зависимости. Команды запускайте из рабочей копии проекта, например из `~/src/ftp-backup-lab`. Устанавливайте скрипт и создавайте конфигурацию учётных данных от имени пользователя, чей crontab и таймер будут выполнять бэкап.

```bash
sudo apt update
sudo apt install bash coreutils tar curl cron
install -Dm755 backup.sh "$HOME/ftp-backup-lab/backup.sh"
mkdir -p "$HOME/ftp-backup-lab/data"
touch "$HOME/ftp-backup-lab/data/example.txt"
mkdir -p -m 700 "$HOME/.config/ftp-backup"
```

Для каждого разрешённого сервера заведите файл с именем `<IPv4>.netrc`. Например, для ServerFTP из примера выполните команды ниже. Имя пользователя должно совпадать с `FTP_LOGIN` на сервере.

```bash
(
    umask 077
    read -rsp 'FTP password: ' ftp_password
    printf '\n'
    printf 'machine 192.168.56.19 login ftpbackup password %s\n' "$ftp_password" \
        > "$HOME/.config/ftp-backup/192.168.56.19.netrc"
    chmod 600 "$HOME/.config/ftp-backup/192.168.56.19.netrc"
)
```

### Ручной запуск

Три примера задают одну сеть. Для первого бэкапа достаточно выполнить одну команду.

```bash
FTP_BACKUP_PORT=2121 "$HOME/ftp-backup-lab/backup.sh" "$HOME/ftp-backup-lab/data" 192.168.56.17/29
FTP_BACKUP_PORT=2121 "$HOME/ftp-backup-lab/backup.sh" "$HOME/ftp-backup-lab/data" 192.168.56.17 29
FTP_BACKUP_PORT=2121 "$HOME/ftp-backup-lab/backup.sh" "$HOME/ftp-backup-lab/data" 192.168.56.17 255.255.255.248
```

Ожидаемый журнал для примера ниже. Имя готового архива скрипт сообщает в последней строке.

```text
Checking FTP at 192.168.56.17:2121
Checking FTP at 192.168.56.18:2121
Checking FTP at 192.168.56.19:2121
Backup saved at ftp://192.168.56.19:2121/...
```

На ServerFTP выполните `sudo tar -tzf /var/lib/ftp-backup/ИМЯ_АРХИВА.tar.gz`, подставив имя из журнала. Для тестового каталога ожидаются `data/` и `data/example.txt`.

### Запуск из cron

Запустите службу командой `sudo systemctl enable --now cron`. Вызовите `crontab -e` от имени пользователя, который делал ручной бэкап, и добавьте задание из `client/crontab.example`. Расписание `30 2 * * *` запускает копирование ежедневно в 02:30 по времени ClientFTP. Для проверки временно используйте `* * * * *`, дождитесь запуска и прочитайте `tail -n 10 "$HOME/ftp-backup-lab/backup.log"`. Затем верните исходное расписание.

### Запуск из systemd

```bash
mkdir -p "$HOME/.config/systemd/user"
install -m644 client/ftp-backup.service client/ftp-backup.timer "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
systemctl --user start ftp-backup.service
systemctl --user enable --now ftp-backup.timer
systemctl --user list-timers ftp-backup.timer
journalctl --user -u ftp-backup.service -n 20 --no-pager
```

Для проверки автоматического запуска временно поменяйте `OnCalendar` в установленном таймере на `*-*-* *:*:00`, выполните `systemctl --user daemon-reload` и `systemctl --user restart ftp-backup.timer`. После проверки верните `OnCalendar=*-*-* 02:30:00` и снова перечитайте и перезапустите таймер. Для работы пользовательского таймера после выхода из сеанса включите `sudo loginctl enable-linger "$USER"`. Проверяйте планировщики по очереди, если хотите видеть в хранилище по одному результату каждого теста.

## Как работает скрипт

1. Проверяет, что первый аргумент — абсолютный путь к существующему каталогу. Преобразует IPv4 и маску в числа, проверяет непрерывность маски.
2. Вычисляет адрес сети побитовым И. Для `192.168.56.17/29` адрес сети — `.16`, широковещательный — `.23`, диапазон хостов — `.17–.22`. Для `/31` проверяются оба адреса, для `/32` — один.
3. Выделяет имя каталога с помощью `basename`. Вызов `tar -C` упаковывает имя каталога и всё его содержимое, включая скрытые файлы. Например, из `/a/b/c/d/dir` в архив входит `dir/…`.
4. Проверяет каждый хостовый адрес на FTP по приветствию `220`. Маска определяет адреса проверок, а файлы `.netrc` определяют, у каких серверов можно попытаться выполнить запись. Если доступа к серверу нет, проверяется следующий адрес.
5. Загружает временный файл `.part` и переименовывает его в `.tar.gz` после передачи. Успешная запись завершает обход с кодом 0. Если весь диапазон исчерпан, возвращается ненулевой код.
