#!/bin/bash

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
                # echo "    📄 Found lock file: $path"

                content=$(gh api repos/$repo/git/blobs/$blob_sha | jq -r '.content' | base64 --decode)

                # Determine lock file type and structure
                if [[ "$path" == *"package-lock.json"* ]]; then
                    # npm lock file - detect version
                    lock_version=$(echo "$content" | jq -r '.lockfileVersion // 1' 2>/dev/null || echo "1")
                    
                    if [[ "$SCAN_MODE" == "full" ]]; then
                        for pkg_ver in "${packages[@]}"; do
                            pkg="${pkg_ver%:*}"
                            ver="${pkg_ver#*:}"
                            
                            if [[ "$lock_version" == "1" ]]; then
                                # npm v1: check in dependencies object
                                if echo "$content" | jq -e --arg pkg "$pkg" --arg ver "$ver" '.dependencies[$pkg].version == $ver' >/dev/null 2>&1; then
                                    echo "      ⚠️ Vulnerability: $pkg@$ver in $repo@$branch/$path"
                                fi
                            else
                                # npm v2/v3: check in packages object
                                if echo "$content" | jq -e --arg pkg "$pkg" --arg ver "$ver" '.packages | to_entries[] | select(.key | contains($pkg)) | .value.version == $ver' >/dev/null 2>&1; then
                                    echo "      ⚠️ Vulnerability: $pkg@$ver in $repo@$branch/$path"
                                fi
                            fi
                        done
                    else
                        for pkg_ver in "${packages[@]}"; do
                            pkg="${pkg_ver%:*}"
                            if echo "$content" | grep -q -e "$pkg"; then
                                echo "      ⚠️ Package match $pkg in $repo@$branch/$path"
                            fi
                        done
                    fi
                    
                elif [[ "$path" == *"yarn.lock"* ]]; then
                    # yarn lock file - detect classic vs berry
                    if echo "$content" | grep -q "^__metadata:"; then
                        # Yarn Berry format
                        if [[ "$SCAN_MODE" == "full" ]]; then
                            for pkg_ver in "${packages[@]}"; do
                                pkg="${pkg_ver%:*}"
                                ver="${pkg_ver#*:}"
                                if echo "$content" | grep -q "\"$pkg@npm.*version: $ver"; then
                                    echo "      ⚠️ Vulnerability: $pkg@$ver in $repo@$branch/$path"
                                fi
                            done
                        else
                            for pkg_ver in "${packages[@]}"; do
                                pkg="${pkg_ver%:*}"
                                if echo "$content" | grep -q "\"$pkg@npm"; then
                                    echo "      ⚠️ Package match $pkg in $repo@$branch/$path"
                                fi
                            done
                        fi
                    else
                        # Yarn Classic format
                        if [[ "$SCAN_MODE" == "full" ]]; then
                            for pkg_ver in "${packages[@]}"; do
                                pkg="${pkg_ver%:*}"
                                ver="${pkg_ver#*:}"
                                if echo "$content" | grep -A 5 "^\".*$pkg.*\":" | grep -q "version \"$ver\""; then
                                    echo "      ⚠️ Vulnerability: $pkg@$ver in $repo@$branch/$path"
                                fi
                            done
                        else
                            for pkg_ver in "${packages[@]}"; do
                                pkg="${pkg_ver%:*}"
                                if echo "$content" | grep -q "^\".*$pkg.*\":"; then
                                    echo "      ⚠️ Package match $pkg in $repo@$branch/$path"
                                fi
                            done
                        fi
                    fi
                    
                elif [[ "$path" == *"pnpm-lock.yaml"* ]]; then
                    # pnpm lock file - detect old vs new format
                    if echo "$content" | grep -q "^lockfileVersion: '6"; then
                        # New pnpm format (v6+)
                        if [[ "$SCAN_MODE" == "full" ]]; then
                            for pkg_ver in "${packages[@]}"; do
                                pkg="${pkg_ver%:*}"
                                ver="${pkg_ver#*:}"
                                if echo "$content" | grep -A 2 "  '$pkg':" | grep -q "version: $ver"; then
                                    echo "      ⚠️ Vulnerability: $pkg@$ver in $repo@$branch/$path"
                                fi
                            done
                        else
                            for pkg_ver in "${packages[@]}"; do
                                pkg="${pkg_ver%:*}"
                                if echo "$content" | grep -q "  '$pkg':"; then
                                    echo "      ⚠️ Package match $pkg in $repo@$branch/$path"
                                fi
                            done
                        fi
                    else
                        # Old pnpm format (v5.x)
                        if [[ "$SCAN_MODE" == "full" ]]; then
                            for pkg_ver in "${packages[@]}"; do
                                pkg="${pkg_ver%:*}"
                                ver="${pkg_ver#*:}"
                                if echo "$content" | grep -q "$pkg: $ver"; then
                                    echo "      ⚠️ Vulnerability: $pkg@$ver in $repo@$branch/$path"
                                fi
                            done
                        else
                            for pkg_ver in "${packages[@]}"; do
                                pkg="${pkg_ver%:*}"
                                if echo "$content" | grep -q "$pkg:"; then
                                    echo "      ⚠️ Package match $pkg in $repo@$branch/$path"
                                fi
                            done
                        fi
                    fi
                fi
            done
        done
#   done

#   HAS_NEXT=$(echo "$RESPONSE" | jq -r '.data.user.repositories.pageInfo.hasNextPage')
#   CURSOR=$(echo "$RESPONSE" | jq -r '.data.user.repositories.pageInfo.endCursor')
# done

read -p "Press Enter to exit..."