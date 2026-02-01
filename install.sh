#!/bin/bash

# Robin - Remnawave Cloudflare Nodes Setup Script
# Description: One-stop interactive setup for Robin monitoring service

set -e

# Colors for better output
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}==============================================${NC}"
echo -e "${BLUE}       Robin - Interactive Setup Script       ${NC}"
echo -e "${BLUE}==============================================${NC}"

# Check for Docker
if ! command -v docker &> /dev/null; then
    echo -e "${RED}Error: Docker is not installed. Please install Docker first.${NC}"
    exit 1
fi

if ! command -v docker-compose &> /dev/null && ! docker compose version &> /dev/null; then
    echo -e "${RED}Error: Docker Compose is not installed. Please install Docker Compose first.${NC}"
    exit 1
fi

# Function to prompt for input with a default value
prompt_input() {
    local prompt_text=$1
    local default_value=$2
    local var_name=$3
    local input_value

    read -p "$(echo -e "${BLUE}${prompt_text}${NC} [${default_value}]: ")" input_value
    if [ -z "$input_value" ]; then
        eval "$var_name=\"$default_value\""
    else
        eval "$var_name=\"$input_value\""
    fi
}

echo -e "\n${GREEN}--- Step 1: Core Configuration ---${NC}"

prompt_input "Enter Remnawave API URL" "https://panel.example.com" REMNAWAVE_URL
prompt_input "Enter Remnawave API Key" "" REMNAWAVE_KEY
prompt_input "Enter Cloudflare API Token" "" CF_TOKEN

echo -e "\n${GREEN}--- Step 2: Telegram Notifications (Optional) ---${NC}"
read -p "Enable Telegram notifications? (y/n) [n]: " ENABLE_TG
if [[ "$ENABLE_TG" =~ ^[Yy]$ ]]; then
    prompt_input "Enter Telegram Bot Token" "" TG_TOKEN
    prompt_input "Enter Telegram Chat ID" "" TG_CHAT_ID
    prompt_input "Enter Telegram Topic ID (Optional)" "" TG_TOPIC_ID
    prompt_input "Enter Telegram Locale (en/ru)" "en" TG_LOCALE
else
    TG_TOKEN=""
    TG_CHAT_ID=""
    TG_TOPIC_ID=""
    TG_LOCALE="en"
fi

echo -e "\n${GREEN}--- Step 3: Health Check Settings ---${NC}"
prompt_input "Health check interval (seconds)" "30" CHECK_INTERVAL
prompt_input "Speed threshold per user (kbps, 0 to disable)" "50" SPEED_THRESHOLD
prompt_input "Min users for speed check" "1" MIN_USERS

echo -e "\n${GREEN}--- Step 4: Generating .env file ---${NC}"
cat > .env << EOF
# Remnawave panel URL and API key
REMNAWAVE_API_URL=${REMNAWAVE_URL}
REMNAWAVE_API_KEY=${REMNAWAVE_KEY}

# Cloudflare token with DNS edit permissions
CLOUDFLARE_API_TOKEN=${CF_TOKEN}

# Telegram configuration
TELEGRAM_BOT_TOKEN=${TG_TOKEN}
TELEGRAM_CHAT_ID=${TG_CHAT_ID}
TELEGRAM_TOPIC_ID=${TG_TOPIC_ID}

# Timezone and format
TIMEZONE=UTC
TIME_FORMAT="%d.%m.%Y %H:%M:%S"
EOF
echo -e "${GREEN}.env file generated successfully.${NC}"

echo -e "\n${GREEN}--- Step 5: Generating config.yml ---${NC}"

# Start building config.yml
cat > config.yml << EOF
remnawave:
  # Health check interval in seconds
  check-interval: ${CHECK_INTERVAL}
  # Minimum speed per user in kilobits per second (kbps). If lower, node is marked as unhealthy. 0 to disable.
  speed-threshold-kbps: ${SPEED_THRESHOLD}
  # Minimum users online required to perform speed check
  min-users-for-speed-check: ${MIN_USERS}

# Domains and DNS zones to manage
domains:
EOF

while true; do
    read -p "$(echo -e "${BLUE}Add a domain? (e.g. example.com) (leave empty to finish): ${NC}")" DOMAIN
    if [ -z "$DOMAIN" ]; then
        break
    fi

    echo "  - domain: $DOMAIN" >> config.yml
    echo "    zones:" >> config.yml

    while true; do
        read -p "$(echo -e "${BLUE}  Add a zone/subdomain for $DOMAIN? (e.g. s1) (leave empty to finish): ${NC}")" ZONE
        if [ -z "$ZONE" ]; then
            break
        fi

        echo "      - name: $ZONE" >> config.yml
        echo "        ttl: 60" >> config.yml
        echo "        proxied: false" >> config.yml
        echo "        ips:" >> config.yml

        echo -e "${BLUE}    Enter IPs for $ZONE.$DOMAIN (comma separated):${NC}"
        read -p "    > " IPS_INPUT
        IFS=',' read -ra ADDR <<< "$IPS_INPUT"
        for ip in "${ADDR[@]}"; do
            echo "          - ${ip// /}" >> config.yml
        done
    done
done

cat >> config.yml << EOF

logging:
  level: INFO

telegram:
  enabled: ${ENABLE_TG:-false}
  locale: ${TG_LOCALE}
  notify:
    node_changes: true
    dns_changes: true
    errors: true
    critical: true
EOF

echo -e "${GREEN}config.yml generated successfully.${NC}"

echo -e "\n${BLUE}==============================================${NC}"
echo -e "${GREEN}Setup Complete!${NC}"
echo -e "${BLUE}==============================================${NC}"

read -p "Do you want to start the service now using Docker Compose? (y/n) [y]: " START_DOCKER
if [[ -z "$START_DOCKER" || "$START_DOCKER" =~ ^[Yy]$ ]]; then
    echo -e "${BLUE}Starting services...${NC}"
    docker compose up -d
    echo -e "${GREEN}Services are starting. You can check logs using: docker compose logs -f${NC}"
else
    echo -e "You can start the service later using: ${BLUE}docker compose up -d${NC}"
fi
