# Практика Ansible: факты, время и шаблон памяти

## Подготовка

На управляющей машине нужны Ansible, Bash и Python 3, на управляемом web1 — SSH и Python 3. Nginx для этой работы не требуется и не изменяется. Замените учебный адрес 192.0.2.11 в inventory.ini и пользователя ubuntu в group_vars/all.yml на реальные. Адрес из диапазона документации, это не готовое подключение.

Если используете существующий репозиторий, перенесите в него facts.yml, with-facts.yml, without-facts.yml, memory.yml, шаблон и scripts/. Сохраните свои inventory.ini, group_vars и host_vars: файлы этого архива не должны их перезаписывать. В существующем inventory web1 должен входить в webservers. Для другого имени группы поменяйте hosts во всех четырёх плейбуках одинаково.

Все команды ниже выполняются из папки проекта. Никаких значений памяти или времени заранее не подставлено. Предполагается ключевой SSH-доступ; при парольном SSH добавьте -k. Для этих задач sudo не нужен.

## 1. Получить факты именно web1

```bash
ansible web1 -i inventory.ini -m ansible.builtin.ping
ansible web1 -i inventory.ini -m ansible.builtin.setup
ansible web1 -i inventory.ini -m ansible.builtin.setup -a 'filter=ansible_memtotal_mb'
ansible web1 -i inventory.ini -m ansible.builtin.setup -a 'filter=ansible_distribution'
ansible web1 -i inventory.ini -m ansible.builtin.setup -a 'filter=ansible_hostname'
```

В setup ключи называются ansible_memtotal_mb, ansible_distribution и ansible_hostname. В плейбуке они доступны как ansible_facts['memtotal_mb'], ansible_facts['distribution'] и ansible_facts['hostname']. ansible_host — адрес подключения, inventory_hostname — псевдоним web1, а hostname — фактическое имя управляемой машины; они могут отличаться.

```bash
ansible-playbook facts.yml -i inventory.ini --limit web1
```

facts.yml содержит ровно две задачи debug с параметром var, как в задании. Сбор фактов включён, поэтому вывод относится к управляемому серверу, а не к управляющей машине.

## 2. Проверить различие измерительных плейбуков

```bash
diff -u with-facts.yml without-facts.yml
ansible-playbook with-facts.yml -i inventory.ini --syntax-check
ansible-playbook without-facts.yml -i inventory.ini --syntax-check
```

Файлы отличаются только gather_facts: true / false. В обоих одна задача debug с постоянным сообщением, без обращения к фактам. В выводе with-facts.yml должен быть Gathering Facts; в without-facts.yml его быть не должно. Локальная задача debug сама по себе не требует SSH-подключения к хосту, поэтому этот замер сравнивает полную стоимость запуска, включая подключение и setup там, где они нужны.

## 3. Выполнить три пары замеров

В Bash выполните эту пару команд три раза и запишите real каждой команды:

```bash
time ansible-playbook with-facts.yml -i inventory.ini --limit web1
time ansible-playbook without-facts.yml -i inventory.ini --limit web1
```

Либо используйте скрипт: он выполняет те же шесть запусков с Bash time, по очереди для каждого варианта, сохраняет реальные длительности и полные логи, затем считает сводку:

```bash
bash scripts/measure.sh
cat results/timings.csv
```

При парольном SSH можно использовать `bash scripts/measure.sh -k`, но время ввода пароля попадёт в real и исказит сравнение. Для чистого опыта подготовьте ключевой доступ.

В results/ будут timings.csv, шесть файлов *.log и шесть файлов *.time. TIMEFORMAT='%R' оставляет в файлах времени только real в секундах. Скрипт завершится ошибкой при неуспешном запуске, а не выдаст его за нормальный замер. Результаты следующего запуска скрипта заменяют предыдущие; сохраните их отдельно, если они нужны.

Сравните все три значения real каждого варианта, медианы и диапазон. Начальное SSH-подключение, кеширование, нагрузка, сеть и настройки fact cache влияют на результат. При нестабильных значениях сделайте больше повторов; не объявляйте единичный медленный запуск устойчивым свойством. Скрипт не отключает ваш глобальный fact cache и не меняет SSH-настройки.

## 4. Сформировать файл по фактам

```bash
ansible-playbook memory.yml -i inventory.ini --limit web1 --diff
```

Точный текст из теории не приложен, поэтому используется явный учебный вариант: shared_buffers равен четверти memtotal_mb, округлённой вниз до целого, с суффиксом MB. Это пример шаблонизации, не рекомендация по настройке рабочей базы. Файл /tmp/pg-memory.conf не подключается к PostgreSQL и не изменяет его конфигурацию. Для рабочих серверов требуется отдельный расчёт с учётом нагрузки, контейнерных лимитов и других служб. /tmp выбран для записи без sudo и может очищаться системой.

Прочитайте файл непосредственно по SSH, подставив своего пользователя и адрес:

```bash
ssh ubuntu@192.0.2.11 'cat /tmp/pg-memory.conf'
ssh ubuntu@192.0.2.11 "grep -Ex \"shared_buffers = '[0-9]+MB'\" /tmp/pg-memory.conf"
ssh ubuntu@192.0.2.11 "if grep -nE '\\{\\{|\\{%|\\{#' /tmp/pg-memory.conf; then echo 'ОШИБКА: осталась разметка Jinja'; exit 1; else echo 'Разметки Jinja нет'; fi"
```

При использовании SSH-ключа или нестандартного порта добавьте те же параметры -i / -p, что требуются вашему соединению. Комментарии в файле допустимы. Строка shared_buffers должна содержать целое число и MB, а не выражение Jinja.

## 5. Проверить повторную запись

Не меняйте шаблон, переменные и конфигурацию сервера. Повторите:

```bash
ansible-playbook memory.yml -i inventory.ini --limit web1 --diff
```

Задача template должна показать ok, итог — changed=0, failed=0, unreachable=0. Это ожидается при прежнем содержимом, правах файла и прежнем значении факта памяти. Если объём памяти или права файла изменились, задача закономерно может показать changed.

## 6. Сохранить исходники в Git

В существующем репозитории:

```bash
git add facts.yml with-facts.yml without-facts.yml memory.yml templates/pg-memory.conf.j2 scripts/ .gitignore
git diff --cached
git commit -m "Add facts demo, timing comparison and memory template"
```

В новой папке сначала выполните git init, затем добавьте также inventory.ini и group_vars/, если они не содержат секретов. Не храните пароли и закрытые ключи в Git. results/ исключён через .gitignore; при необходимости результаты можно сохранить отдельно после проверки на чувствительные данные (факты и пути в логах могут раскрывать сведения о сервере).

## Что проверено при сборке архива

Локально проверены состав архива, единственное различие with-facts.yml / without-facts.yml, синтаксис Bash и Python скриптов. Команды Ansible и SSH к вашему серверу при сборке не запускались. Реальные факты, результаты template, наличие или отсутствие Gathering Facts и замеры real нужно получить описанными командами. В архиве нет вымышленных результатов измерений.
