# shellcheck shell=bash disable=SC2034  # sourced: the variable is used by prior-review.sh
# Shared jq for the ssak-review scripts (sourced, not run).
# No "\\" in jq programs: Git Bash on Windows turns it into "\" when calling gh.exe. Use [[:space:]] and the like.

# Over the pulls/<n>/files pages, for post-review.sh: the lines a comment can sit on, as
# "<path>\t<first>\t<last>" per diff hunk on the new-file side. A file with no patch (binary, too large) has none.
HUNKS_JQ='.[] | .filename as $f | (.patch // "") |
  [scan("@@ -[0-9,]+ [+]([0-9]+)(,([0-9]+))? @@")][] | (.[0] | tonumber) as $s |
  [$f, $s, $s + ((.[2] // "1") | tonumber) - 1] | @tsv'

# Filters for two independently paginated GraphQL connections.
REVIEWS_JQ='.data | .viewer.login as $me | .repository.pullRequest.reviews.nodes[] |
  select(.author.login == $me and .state != "PENDING") |
  "reviewed \(.commit.oid // "unknown") \(.url)"'
REVIEW_THREADS_JQ='.data | .viewer.login as $me | .repository.pullRequest.reviewThreads.nodes[] |
  select(.comments.nodes[0].author.login == $me) |
  "comment \(if .isResolved then "resolved" else "open" end) \(if .isOutdated then "outdated" else "current" end) \(.path):\(.line // .originalLine // 0) \(.comments.nodes[0].url) | \(.comments.nodes[0].body | gsub("[[:space:]]+"; " ") | .[:200])"'
