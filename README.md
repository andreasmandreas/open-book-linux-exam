# Linux Administration (ICS0021): open-book exam notes

Study and reference notes for the ICS0021 Linux Administration exam (RHEL / Rocky Linux 9).

## Where to find what

| File | Use it for |
| --- | --- |
| [00 - Practical Exam Quick Reference](00%20-%20Practical%20Exam%20Quick%20Reference.md) | **Start here during the exam.** Command templates and man page names by task: users, permissions, systemd, logging, networking, SSH, firewall, packages, SELinux, storage, boot recovery, containers |
| [03 - Bash Scripting Cheat Sheet](03%20-%20Bash%20Scripting%20Cheat%20Sheet.md) | Script skeleton, arguments, tests, loops, arrays, `getopts`, `trap`, text-processing tools |
| [08 - systemd Service and Timer Guide](08%20-%20systemd%20Service%20and%20Timer%20Guide.md) | Step-by-step `.service` + `.timer`, which fields are needed or not, `OnCalendar` syntax, man pages, troubleshooting |
| [09 - Config File Paths Reference](09%20-%20Config%20File%20Paths%20Reference.md) | Default config, data and log paths for every topic (weeks 2–15), plus how to find config files with `rpm -qc` |
| [bash_practice/](bash_practice/) | My own practice scripts (greet, sum, whatis, backup, diskcheck, failedlogins), as written while practising |
| [Full study guide](Linux%20Administration%20Exam%20Study%20Guide%20-%20Full.md) | All weeks in one file: best for **Ctrl+F** searches |
| [week-by-week/](week-by-week/) | The same guide split into one file per lecture week |
| [extended/](extended/) | Longer version of every week: concepts explained, step-by-step walkthroughs, worked exam scenarios and common mistakes |

### Weeks

| Week | Topic | Extended |
| --- | --- | --- |
| 02 | [Terminal man pages Bash streams environment Vim](week-by-week/Week%2002%20-%20Terminal%20man%20pages%20Bash%20streams%20environment%20Vim.md) | [extended](extended/Week%2002%20-%20Terminal%20man%20pages%20Bash%20streams%20environment%20Vim%20%28extended%29.md) |
| 03 | [Users groups passwords su and sudo PAM](week-by-week/Week%2003%20-%20Users%20groups%20passwords%20su%20and%20sudo%20PAM.md) | [extended](extended/Week%2003%20-%20Users%20groups%20passwords%20su%20and%20sudo%20PAM%20%28extended%29.md) |
| 04 | [Files permissions special bits umask ACLs find](week-by-week/Week%2004%20-%20Files%20permissions%20special%20bits%20umask%20ACLs%20find.md) | [extended](extended/Week%2004%20-%20Files%20permissions%20special%20bits%20umask%20ACLs%20find%20%28extended%29.md) |
| 05 | [Bash scripting at cron anacron](week-by-week/Week%2005%20-%20Bash%20scripting%20at%20cron%20anacron.md) | [extended](extended/Week%2005%20-%20Bash%20scripting%20at%20cron%20anacron%20%28extended%29.md) |
| 06 | [Processes signals scheduling daemons systemd](week-by-week/Week%2006%20-%20Processes%20signals%20scheduling%20daemons%20systemd.md) | [extended](extended/Week%2006%20-%20Processes%20signals%20scheduling%20daemons%20systemd%20%28extended%29.md) |
| 07 | [Time synchronization and logging](week-by-week/Week%2007%20-%20Time%20synchronization%20and%20logging.md) | [extended](extended/Week%2007%20-%20Time%20synchronization%20and%20logging%20%28extended%29.md) |
| 08 | [Networking basics](week-by-week/Week%2008%20-%20Networking%20basics.md) | [extended](extended/Week%2008%20-%20Networking%20basics%20%28extended%29.md) |
| 09 | [Advanced SSH archiving and file transfer](week-by-week/Week%2009%20-%20Advanced%20SSH%20archiving%20and%20file%20transfer.md) | [extended](extended/Week%2009%20-%20Advanced%20SSH%20archiving%20and%20file%20transfer%20%28extended%29.md) |
| 10 | [Name resolution NAT forwarding and firewalls](week-by-week/Week%2010%20-%20Name%20resolution%20NAT%20forwarding%20and%20firewalls.md) | [extended](extended/Week%2010%20-%20Name%20resolution%20NAT%20forwarding%20and%20firewalls%20%28extended%29.md) |
| 11 | [Software installs RPM DNF repositories building RPMs](week-by-week/Week%2011%20-%20Software%20installs%20RPM%20DNF%20repositories%20building%20RPMs.md) | [extended](extended/Week%2011%20-%20Software%20installs%20RPM%20DNF%20repositories%20building%20RPMs%20%28extended%29.md) |
| 12 | [SELinux](week-by-week/Week%2012%20-%20SELinux.md) | [extended](extended/Week%2012%20-%20SELinux%20%28extended%29.md) |
| 13 | [Storage management](week-by-week/Week%2013%20-%20Storage%20management.md) | [extended](extended/Week%2013%20-%20Storage%20management%20%28extended%29.md) |
| 14 | [Boot process and troubleshooting](week-by-week/Week%2014%20-%20Boot%20process%20and%20troubleshooting.md) | [extended](extended/Week%2014%20-%20Boot%20process%20and%20troubleshooting%20%28extended%29.md) |
| 15 | [Services and containers](week-by-week/Week%2015%20-%20Services%20and%20containers.md) | [extended](extended/Week%2015%20-%20Services%20and%20containers%20%28extended%29.md) |

## Other resources

- [Linux admin exam survival pack](https://kafeshka.cc/linux-exam-survival/) by a classmate: commands for every week (W1–W15 and the Red Hat review labs), each explained part by part, with tips and links to the source slides.

## Quick tips

- Find a man page by keyword: `man -k <word>`; find the package for a command: `dnf provides '*/<command>'`.
- Make every change persistent (`--permanent`, `enable`, fstab, `setsebool -P` …) and verify it, ideally after a reboot.
