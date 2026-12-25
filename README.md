# docker-rclone-copy

### Creds to bcardiff and robinostlund for the work for this docker container (this is a forked version)

Docker image to perform a [rclone](http://rclone.org) copy based on a cron schedule.

## Usage

### Configure rclone

rclone needs a configuration file where credentials to access different storage provider are kept.

By default, this image uses a file `/config/rclone.conf` and a mounted volume may be used to keep that information persisted.

A first run of the container can help in the creation of the file, but feel free to manually create one.

```
$ mkdir config
$ docker run --rm -it -v $(pwd)/config:/config ghcr.io/rikardronnkvist/docker-rclone-copy:latest
```

### Perform copy in a daily basis

A few environment variables allow you to customize the behavior of the copy:

* `COPY_SRC` source location for `rclone copy` command
* `COPY_DEST` destination location for `rclone copy` command
* `CRON` crontab schedule `0 0 * * *` to perform copy every midnight
* `FORCE_COPY` set variable to perform a copy upon boot
* `COPY_OPTS` additional options for `rclone copy` command. Defaults to `-v`
* `TZ` set the [timezone](https://en.wikipedia.org/wiki/List_of_tz_database_time_zones) to use for the cron and log
* `CHECK_URL` [healthchecks.io](https://healthchecks.io) url or similar cron monitoring to perform curl before and after a copy (no trailing slash)


```bash
$ docker run --rm -it -v $(pwd)/config:/config -v /path/to/source:/source -e COPY_SRC="/source" -e COPY_DEST="dest:path" -e TZ="Europe/Stockholm" -e CRON="0 0 * * *" -e  FORCE_COPY=1 ghcr.io/rikardronnkvist/docker-rclone-copy:latest
```

### Logging

Everything is logged to stdout, so a Docker log collector such as Grafana Alloy can send it to Loki. Every run ends with a summary line in logfmt, at level `INFO` or, on failure, `ERROR`:

```
[2026-12-25 04:02:38] [INFO ] SUMMARY status=success duration_s=156 errors=0 files=1143 checks=2572 size_bytes=1602022801
```

* `status` is `success`, `failure` or `skipped` (empty source, or a previous copy still running)
* `errors` is the number of error lines from rclone, including errors that a retry solved, and at least 1 on failure
* `files`, `checks` and `size_bytes` come from the rclone stats, and are left out if `COPY_OPTS` hides them

Example Loki query, where the label depends on your collector:

```logql
{service="rclone-copy_rclone-copy"} |= "SUMMARY" | logfmt | status="failure"
```

See [rclone copy docs](https://rclone.org/commands/rclone_copy/) for source/dest syntax and additional options.
