"""perflab: log analytics and paired statistics for one application's text log.

Standard library only. The parsers are bound to the log format of a single
application (see README, "Read this first: limits").

    python -m perflab.summary   <log.txt> [first line]
    python -m perflab.audit     <bench folder> <run> [<run> ...]
    python -m perflab.per_phase <bench folder> <run> [<run> ...]
    python -m perflab.pacing    <log.txt> [<log.txt> ...]
    python -m perflab.compare   <run folder A> <run folder B>
"""
