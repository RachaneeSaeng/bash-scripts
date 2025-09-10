#!/bin/bash

# Source the vulnerability scanner functions
source "$(dirname "$0")/vulnerability-scanner.sh"

ORG="RachaneeSaeng"

# Choose scan mode: "full" for package+version, "name" for package name only
SCAN_MODE="full"

# npm packages and versions (bash 3 compatible format)
packages=(
    "ansi-styles:4.3.0"
    "debug:4.4.2"
    "chalk:5.6.1"
    "supports-color:10.2.1"
    "strip-ansi:7.1.1"
    "ansi-regex:6.2.1"
    "wrap-ansi:9.0.1"
    "color-convert:3.1.1"
    "color-name:2.0.1"
    "is-arrayish:0.3.3"
    "slice-ansi:7.1.1"
    "color:5.0.1"
    "color-string:2.1.1"
    "simple-swizzle:0.2.3"
    "supports-hyperlinks:4.1.1"
    "has-ansi:6.0.1"
    "chalk-template:1.1.1"
    "backslash:0.2.1"
)

CURSOR=""
HAS_NEXT=true

# while [ "$HAS_NEXT" == "true" ]; do
#   if [ -z "$CURSOR" ]; then
#     AFTER=""
#   else
#     AFTER=", after: \"$CURSOR\""
#   fi

#     RESPONSE=$(gh api graphql -f query="query {
#         user(login: \"$ORG\") {
#         repositories(first: 20$AFTER) {
#             nodes {
#                 nameWithOwner
#                 languages(first: 10) {
#                     nodes {
#                     name
#                     }
#                 }
#             }
#             pageInfo {
#                 hasNextPage
#                 endCursor
#             }
#         }
#         }
#     }")

  # Filter repos that have JavaScript or TypeScript and not starting with "Comm"
  # echo "$RESPONSE" \
  #   | jq -r '
  #       .data.user.repositories.nodes[]
  #       | select(any(.languages.nodes[]?.name; . == "JavaScript" or . == "TypeScript"))
  #       | .nameWithOwner
  #     ' \
  #   | grep -Ev '^RachaneeSaeng/react' \
  #   | sort -u \
  #   | while read -r repo; do
        repo="RachaneeSaeng/example-app-with-vulnerable-pacakges"
        echo "🔍 Scanning $repo..."

        # branches=$(gh api repos/$repo/branches --jq '
        #         .[].name
        #         | select(
        #             . == "main"
        #             or . == "master"
        #             or . == "staging"
        #             or startswith("hotfix")
        #             or startswith("release")
        #             )
        #         ')

        branches=("main")

        for branch in "${branches[@]}"; do
            echo "  🌿 Branch: $branch"

            # sha=$(gh api repos/$repo/branches/$branch --jq '.commit.sha') 
            sha=$(gh api repos/$repo/branches/$branch --jq '.commit.sha' 2>/dev/null || true)

            if [ -z "$sha" ]; then
                echo "Branch $branch not found in $repo, skipping..."
                continue
            fi

            tree=$(gh api repos/$repo/git/trees/$sha?recursive=1)

            echo "$tree" | jq -c '.tree[] | select(.path | test("(package-lock\\.json|pnpm-lock\\.yaml|yarn\\.lock)$"))' | while read -r file; do
                path=$(echo "$file" | jq -r '.path')
                blob_sha=$(echo "$file" | jq -r '.sha')
                echo "    📄 Found lock file: $path"

                content=$(gh api repos/$repo/git/blobs/$blob_sha | jq -r '.content' | base64 --decode)

                # Use the new scan_lock_file function
                scan_results=$(scan_lock_file "$repo@$branch/$path" "$content" "${packages[@]}")
                
                if [[ -n "$scan_results" ]]; then
                    echo "$scan_results" | while IFS=: read -r result_type pkg version file_path; do
                        if [[ "$result_type" == "VULNERABILITY" ]]; then
                            echo "      ⚠️ Vulnerability: $pkg@$version in $file_path"
                        elif [[ "$result_type" == "PACKAGE_MATCH" ]]; then
                            echo "      ⚠️ Package match $pkg in $file_path"
                        fi
                    done
                fi
            done
        done
#   done

#   HAS_NEXT=$(echo "$RESPONSE" | jq -r '.data.user.repositories.pageInfo.hasNextPage')
#   CURSOR=$(echo "$RESPONSE" | jq -r '.data.user.repositories.pageInfo.endCursor')
# done

read -p "Press Enter to exit..."