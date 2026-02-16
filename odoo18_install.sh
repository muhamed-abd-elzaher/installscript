#!/bin/bash
################################################################################
# Script for installing Odoo 18 on Ubuntu 24.04 LTS
# Author: Generated for Muhamed
# Date: 2026-02-16
#-------------------------------------------------------------------------------
# Features:
#   - Odoo 18 Community or Enterprise
#   - PostgreSQL 16
#   - Python 3.12 venv
#   - wkhtmltopdf (0.12.6.1 from Ubuntu repos)
#   - Nginx reverse proxy (port 80 → 8069, longpolling 8072)
#   - Systemd service with auto-start
#   - Configurable parameters
################################################################################

#--------------------------------------------------
# Configuration - Modify these as needed
#--------------------------------------------------

# System user for Odoo
OE_USER="odoo18"

# Odoo home directory
OE_HOME="/opt/${OE_USER}"

# Odoo server directory
OE_HOME_EXT="${OE_HOME}/${OE_USER}-server"

# Odoo version
OE_VERSION="18.0"

# Odoo port
OE_PORT="8069"

# Longpolling port
LONGPOLLING_PORT="8072"

# Odoo config file name
OE_CONFIG="${OE_USER}-server"

# Enterprise (True/False)
IS_ENTERPRISE="False"

# Install wkhtmltopdf (True/False)
INSTALL_WKHTMLTOPDF="True"

# Install Nginx (True/False)
INSTALL_NGINX="True"

# Server domain or IP for Nginx
# Use your domain name or server IP
WEBSITE_NAME="_"

# Superadmin password
GENERATE_RANDOM_PASSWORD="True"
OE_SUPERADMIN="admin"

# PostgreSQL version
PG_VERSION="16"

# Number of Odoo workers (0 = multithreading mode, recommended: CPU cores * 2 + 1)
WORKERS=0

# Custom addons path
CUSTOM_ADDONS="${OE_HOME}/custom/addons"

#--------------------------------------------------
# Colors for output
#--------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

print_status() { echo -e "${CYAN}[*]${NC} $1"; }
print_success() { echo -e "${GREEN}[✓]${NC} $1"; }
print_warning() { echo -e "${YELLOW}[!]${NC} $1"; }
print_error() { echo -e "${RED}[✗]${NC} $1"; }
print_header() {
    echo ""
    echo -e "${GREEN}========================================${NC}"
    echo -e "${GREEN}  $1${NC}"
    echo -e "${GREEN}========================================${NC}"
    echo ""
}

#--------------------------------------------------
# Check if running as root
#--------------------------------------------------
if [[ $EUID -ne 0 ]]; then
   print_error "This script must be run as root (use sudo)"
   exit 1
fi

print_header "Odoo 18 Installation on Ubuntu 24.04"
echo "  User:       ${OE_USER}"
echo "  Home:       ${OE_HOME}"
echo "  Version:    ${OE_VERSION}"
echo "  Port:       ${OE_PORT}"
echo "  Enterprise: ${IS_ENTERPRISE}"
echo "  Nginx:      ${INSTALL_NGINX}"
echo ""

#--------------------------------------------------
# Step 1: Update & Upgrade Server
#--------------------------------------------------
print_header "Step 1: Updating System"
apt-get update -y && apt-get upgrade -y
apt-get install -y locales
locale-gen en_US.UTF-8
update-locale LANG=en_US.UTF-8
print_success "System updated"

#--------------------------------------------------
# Step 2: Install PostgreSQL
#--------------------------------------------------
print_header "Step 2: Installing PostgreSQL ${PG_VERSION}"

# Install prerequisites
apt-get install -y gnupg2 curl ca-certificates lsb-release

# Add PostgreSQL official repo
curl -fsSL https://www.postgresql.org/media/keys/ACCC4CF8.asc | gpg --dearmor -o /etc/apt/trusted.gpg.d/postgresql.gpg
echo "deb http://apt.postgresql.org/pub/repos/apt $(lsb_release -cs)-pgdg main" > /etc/apt/sources.list.d/pgdg.list
apt-get update -y
apt-get install -y postgresql-${PG_VERSION} postgresql-client-${PG_VERSION}

# Start and enable PostgreSQL
systemctl start postgresql
systemctl enable postgresql

# Create Odoo database user
su - postgres -c "createuser -s ${OE_USER}" 2>/dev/null || true
print_success "PostgreSQL ${PG_VERSION} installed and configured"

#--------------------------------------------------
# Step 3: Create Odoo System User
#--------------------------------------------------
print_header "Step 3: Creating System User"

adduser --system --quiet --shell=/bin/bash --home=${OE_HOME} --gecos 'Odoo' --group ${OE_USER} 2>/dev/null || true
adduser ${OE_USER} sudo 2>/dev/null || true
print_success "System user '${OE_USER}' created"

#--------------------------------------------------
# Step 4: Install Dependencies
#--------------------------------------------------
print_header "Step 4: Installing Python & System Dependencies"

apt-get install -y \
    git \
    python3 \
    python3-pip \
    python3-dev \
    python3-venv \
    python3-wheel \
    python3-setuptools \
    build-essential \
    wget \
    libxslt1-dev \
    libzip-dev \
    libldap2-dev \
    libsasl2-dev \
    libpq-dev \
    libpng-dev \
    libjpeg-dev \
    libfreetype6-dev \
    liblcms2-dev \
    libblas-dev \
    libatlas-base-dev \
    libffi-dev \
    libxml2-dev \
    libxslt-dev \
    zlib1g-dev \
    node-less \
    npm \
    xfonts-75dpi \
    xfonts-base \
    xfonts-encodings \
    xfonts-utils \
    fontconfig \
    libx11-6 \
    libxcb1 \
    libxext6 \
    libxrender1 \
    gdebi-core \
    fail2ban

# Install rtlcss for RTL support (important for Arabic)
npm install -g rtlcss
print_success "System dependencies installed"

#--------------------------------------------------
# Step 5: Install wkhtmltopdf
#--------------------------------------------------
if [ "${INSTALL_WKHTMLTOPDF}" = "True" ]; then
    print_header "Step 5: Installing wkhtmltopdf"

    ARCH=$(dpkg --print-architecture)
    if [ "${ARCH}" = "amd64" ]; then
        WKHTMLTOPDF_URL="https://github.com/wkhtmltopdf/packaging/releases/download/0.12.6.1-3/wkhtmltox_0.12.6.1-3.jammy_amd64.deb"
    elif [ "${ARCH}" = "arm64" ]; then
        WKHTMLTOPDF_URL="https://github.com/wkhtmltopdf/packaging/releases/download/0.12.6.1-3/wkhtmltox_0.12.6.1-3.jammy_arm64.deb"
    else
        print_warning "Unsupported architecture for wkhtmltopdf: ${ARCH}"
        print_status "Installing from Ubuntu repos instead..."
        apt-get install -y wkhtmltopdf
    fi

    if [ -n "${WKHTMLTOPDF_URL}" ]; then
        wget -q "${WKHTMLTOPDF_URL}" -O /tmp/wkhtmltox.deb
        if dpkg -i /tmp/wkhtmltox.deb 2>/dev/null; then
            print_success "wkhtmltopdf installed from package"
        else
            apt-get install -f -y
            dpkg -i /tmp/wkhtmltox.deb
        fi
        rm -f /tmp/wkhtmltox.deb
    fi

    # Fallback: install from Ubuntu repos if not already installed
    if ! command -v wkhtmltopdf &>/dev/null; then
        print_warning "Falling back to Ubuntu wkhtmltopdf package"
        apt-get install -y wkhtmltopdf
    fi

    print_success "wkhtmltopdf $(wkhtmltopdf --version 2>/dev/null || echo 'installed')"
else
    print_warning "Skipping wkhtmltopdf installation"
fi

#--------------------------------------------------
# Step 6: Clone Odoo from GitHub
#--------------------------------------------------
print_header "Step 6: Cloning Odoo ${OE_VERSION}"

su - ${OE_USER} -c "git clone --depth 1 --branch ${OE_VERSION} https://www.github.com/odoo/odoo ${OE_HOME_EXT}/"
print_success "Odoo ${OE_VERSION} Community cloned"

# Enterprise
if [ "${IS_ENTERPRISE}" = "True" ]; then
    print_status "Cloning Odoo Enterprise..."
    su - ${OE_USER} -c "git clone --depth 1 --branch ${OE_VERSION} https://www.github.com/odoo/enterprise ${OE_HOME}/enterprise/addons"

    if [ $? -ne 0 ]; then
        print_error "Enterprise clone failed! You need GitHub access to odoo/enterprise."
        print_warning "Continuing with Community only..."
    else
        print_success "Odoo Enterprise cloned"
    fi
fi

#--------------------------------------------------
# Step 7: Create Python Virtual Environment
#--------------------------------------------------
print_header "Step 7: Setting up Python Virtual Environment"

su - ${OE_USER} -c "python3 -m venv ${OE_HOME}/venv"

# Install Python dependencies
su - ${OE_USER} -c "${OE_HOME}/venv/bin/pip install --upgrade pip setuptools wheel"
su - ${OE_USER} -c "${OE_HOME}/venv/bin/pip install -r ${OE_HOME_EXT}/requirements.txt"

# Install extra useful packages
su - ${OE_USER} -c "${OE_HOME}/venv/bin/pip install phonenumbers watchdog psycopg2-binary python-ldap"

print_success "Python virtual environment ready"

#--------------------------------------------------
# Step 8: Create Directories
#--------------------------------------------------
print_header "Step 8: Creating Directories"

mkdir -p ${CUSTOM_ADDONS}
mkdir -p /var/log/${OE_USER}

chown -R ${OE_USER}:${OE_USER} ${OE_HOME}/
chown -R ${OE_USER}:${OE_USER} /var/log/${OE_USER}

print_success "Directories created"

#--------------------------------------------------
# Step 9: Generate Password
#--------------------------------------------------
if [ "${GENERATE_RANDOM_PASSWORD}" = "True" ]; then
    OE_SUPERADMIN=$(openssl rand -base64 18 | tr -d '/+=' | head -c 16)
    print_success "Random master password generated"
fi

#--------------------------------------------------
# Step 10: Create Odoo Config File
#--------------------------------------------------
print_header "Step 10: Creating Configuration File"

# Build addons path
ADDONS_PATH="${OE_HOME_EXT}/addons,${CUSTOM_ADDONS}"
if [ "${IS_ENTERPRISE}" = "True" ] && [ -d "${OE_HOME}/enterprise/addons" ]; then
    ADDONS_PATH="${OE_HOME}/enterprise/addons,${ADDONS_PATH}"
fi

cat <<EOF > /etc/${OE_CONFIG}.conf
[options]
; This is the password that allows database operations:
admin_passwd = ${OE_SUPERADMIN}

; Database settings
db_host = False
db_port = False
db_user = ${OE_USER}
db_password = False
;db_name = False
;db_filter = %d
;list_db = True

; Paths
addons_path = ${ADDONS_PATH}
data_dir = ${OE_HOME}/.local/share/Odoo

; Server settings
http_port = ${OE_PORT}
;gevent_port = ${LONGPOLLING_PORT}
;proxy_mode = True

; Workers (0 = multithreading, recommended for production: CPU * 2 + 1)
workers = ${WORKERS}
;max_cron_threads = 2

; Limits
;limit_memory_hard = 2684354560
;limit_memory_soft = 2147483648
;limit_request = 8192
;limit_time_cpu = 600
;limit_time_real = 1200
;limit_time_real_cron = -1

; Logging
logfile = /var/log/${OE_USER}/${OE_CONFIG}.log
log_level = info
;log_handler = :INFO
logrotate = True

; Security
;xmlrpc_interface =
;netrpc_interface =
EOF

chown ${OE_USER}:${OE_USER} /etc/${OE_CONFIG}.conf
chmod 640 /etc/${OE_CONFIG}.conf

print_success "Config file: /etc/${OE_CONFIG}.conf"

#--------------------------------------------------
# Step 11: Create Systemd Service
#--------------------------------------------------
print_header "Step 11: Creating Systemd Service"

cat <<EOF > /etc/systemd/system/${OE_CONFIG}.service
[Unit]
Description=Odoo 18 - ${OE_CONFIG}
Requires=postgresql.service
After=network.target postgresql.service

[Service]
Type=simple
SyslogIdentifier=${OE_CONFIG}
PermissionsStartOnly=true
User=${OE_USER}
Group=${OE_USER}

ExecStart=${OE_HOME}/venv/bin/python3 ${OE_HOME_EXT}/odoo-bin -c /etc/${OE_CONFIG}.conf
WorkingDirectory=${OE_HOME_EXT}

StandardOutput=journal+console
StandardError=journal+console

# Restart policy
Restart=on-failure
RestartSec=5

# Resource limits
LimitNOFILE=65536
LimitNPROC=4096

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable ${OE_CONFIG}.service

print_success "Systemd service created: ${OE_CONFIG}.service"

#--------------------------------------------------
# Step 12: Install & Configure Nginx
#--------------------------------------------------
if [ "${INSTALL_NGINX}" = "True" ]; then
    print_header "Step 12: Installing & Configuring Nginx"

    apt-get install -y nginx

    # Remove default config
    rm -f /etc/nginx/sites-enabled/default

    cat <<EOF > /etc/nginx/sites-available/${OE_CONFIG}
# Odoo 18 Nginx Configuration
upstream odoo {
    server 127.0.0.1:${OE_PORT};
}

upstream odoochat {
    server 127.0.0.1:${LONGPOLLING_PORT};
}

# Redirect non-www to www (optional, uncomment if needed)
# server {
#     listen 80;
#     server_name example.com;
#     return 301 http://www.example.com\$request_uri;
# }

server {
    listen 80;
    server_name ${WEBSITE_NAME};

    # Proxy settings
    proxy_read_timeout 720s;
    proxy_connect_timeout 720s;
    proxy_send_timeout 720s;

    # Headers
    proxy_set_header X-Forwarded-Host \$http_host;
    proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto \$scheme;
    proxy_set_header X-Real-IP \$remote_addr;
    proxy_set_header Host \$http_host;

    # Increase max upload size (for importing large files)
    client_max_body_size 512m;

    # Cache static files
    location ~* /web/static/ {
        proxy_cache_valid 200 90m;
        proxy_buffering on;
        expires 864000;
        proxy_pass http://odoo;
    }

    # Longpolling / websocket
    location /websocket {
        proxy_pass http://odoochat;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header X-Real-IP \$remote_addr;
    }

    # Main Odoo
    location / {
        proxy_redirect off;
        proxy_pass http://odoo;
    }

    # Gzip compression
    gzip_types text/css text/scss text/plain text/xml application/xml application/json application/javascript;
    gzip on;

    # Access & Error logs
    access_log /var/log/nginx/${OE_CONFIG}-access.log;
    error_log /var/log/nginx/${OE_CONFIG}-error.log;
}
EOF

    ln -sf /etc/nginx/sites-available/${OE_CONFIG} /etc/nginx/sites-enabled/${OE_CONFIG}

    # Test nginx config
    nginx -t

    systemctl restart nginx
    systemctl enable nginx

    # Enable proxy_mode in Odoo config since Nginx is in front
    sed -i 's/;proxy_mode = True/proxy_mode = True/' /etc/${OE_CONFIG}.conf

    # If workers = 0, set workers for production behind Nginx
    if [ "${WORKERS}" = "0" ]; then
        print_warning "Workers = 0 (multithreading). For production with Nginx, consider setting workers > 0"
        print_status "You can change this in /etc/${OE_CONFIG}.conf"
    fi

    # Enable gevent port for websocket/longpolling
    sed -i 's/;gevent_port = '"${LONGPOLLING_PORT}"'/gevent_port = '"${LONGPOLLING_PORT}"'/' /etc/${OE_CONFIG}.conf

    print_success "Nginx configured as reverse proxy"
fi

#--------------------------------------------------
# Step 13: Configure Firewall
#--------------------------------------------------
print_header "Step 13: Configuring Firewall"

if command -v ufw &>/dev/null; then
    ufw allow 22/tcp
    ufw allow 80/tcp
    ufw allow 443/tcp
    # Allow Odoo port only from localhost (since Nginx is proxying)
    if [ "${INSTALL_NGINX}" = "True" ]; then
        ufw delete allow ${OE_PORT}/tcp 2>/dev/null || true
    else
        ufw allow ${OE_PORT}/tcp
    fi
    echo "y" | ufw enable 2>/dev/null || true
    print_success "Firewall configured"
else
    print_warning "UFW not found, skipping firewall configuration"
fi

#--------------------------------------------------
# Step 14: Create Log Rotation
#--------------------------------------------------
print_header "Step 14: Setting up Log Rotation"

cat <<EOF > /etc/logrotate.d/${OE_CONFIG}
/var/log/${OE_USER}/*.log {
    weekly
    rotate 12
    compress
    delaycompress
    missingok
    notifempty
    copytruncate
    su ${OE_USER} ${OE_USER}
}
EOF

print_success "Log rotation configured"

#--------------------------------------------------
# Step 15: Start Odoo
#--------------------------------------------------
print_header "Step 15: Starting Odoo 18"

systemctl start ${OE_CONFIG}.service

# Wait for Odoo to start
sleep 5

if systemctl is-active --quiet ${OE_CONFIG}.service; then
    print_success "Odoo 18 is running!"
else
    print_error "Odoo failed to start. Check logs:"
    print_status "sudo journalctl -u ${OE_CONFIG}.service -n 50"
    print_status "sudo cat /var/log/${OE_USER}/${OE_CONFIG}.log"
fi

#--------------------------------------------------
# Installation Summary
#--------------------------------------------------
print_header "Installation Complete!"

SERVER_IP=$(hostname -I | awk '{print $1}')

echo -e "${GREEN}╔══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║${NC}  Odoo 18 Installation Summary                               ${GREEN}║${NC}"
echo -e "${GREEN}╠══════════════════════════════════════════════════════════════╣${NC}"
echo -e "${GREEN}║${NC}                                                              ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}  ${CYAN}Version:${NC}        Odoo ${OE_VERSION}                                 ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}  ${CYAN}System User:${NC}    ${OE_USER}                                    ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}  ${CYAN}Config File:${NC}    /etc/${OE_CONFIG}.conf              ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}  ${CYAN}Log File:${NC}       /var/log/${OE_USER}/${OE_CONFIG}.log  ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}  ${CYAN}Odoo Home:${NC}      ${OE_HOME}                              ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}  ${CYAN}Custom Addons:${NC}  ${CUSTOM_ADDONS}            ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}  ${CYAN}Service Name:${NC}   ${OE_CONFIG}.service                  ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}                                                              ${GREEN}║${NC}"
if [ "${INSTALL_NGINX}" = "True" ]; then
echo -e "${GREEN}║${NC}  ${CYAN}Access URL:${NC}     http://${SERVER_IP}                        ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}  ${YELLOW}(Nginx proxying port 80 → ${OE_PORT})${NC}                         ${GREEN}║${NC}"
else
echo -e "${GREEN}║${NC}  ${CYAN}Access URL:${NC}     http://${SERVER_IP}:${OE_PORT}                   ${GREEN}║${NC}"
fi
echo -e "${GREEN}║${NC}                                                              ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}  ${CYAN}Master Password:${NC} ${YELLOW}${OE_SUPERADMIN}${NC}"
echo -e "${GREEN}║${NC}                                                              ${GREEN}║${NC}"
echo -e "${GREEN}╠══════════════════════════════════════════════════════════════╣${NC}"
echo -e "${GREEN}║${NC}  ${CYAN}Useful Commands:${NC}                                           ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}                                                              ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}  Start:    sudo systemctl start ${OE_CONFIG}       ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}  Stop:     sudo systemctl stop ${OE_CONFIG}        ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}  Restart:  sudo systemctl restart ${OE_CONFIG}     ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}  Status:   sudo systemctl status ${OE_CONFIG}      ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}  Logs:     sudo tail -f /var/log/${OE_USER}/${OE_CONFIG}.log ${GREEN}║${NC}"
echo -e "${GREEN}║${NC}                                                              ${GREEN}║${NC}"
echo -e "${GREEN}╚══════════════════════════════════════════════════════════════╝${NC}"
echo ""

if [ "${INSTALL_NGINX}" = "True" ]; then
    print_warning "IMPORTANT: If using workers > 0, update /etc/${OE_CONFIG}.conf:"
    echo "   workers = $(( $(nproc) * 2 + 1 ))"
    echo "   max_cron_threads = 2"
    echo "   limit_memory_hard = 2684354560"
    echo "   limit_memory_soft = 2147483648"
    echo "   limit_time_cpu = 600"
    echo "   limit_time_real = 1200"
    echo ""
fi

print_success "Done! Access Odoo at: http://${SERVER_IP}"
