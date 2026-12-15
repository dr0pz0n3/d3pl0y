#!/bin/bash
# build.sh
# Created on: Fri 24 Apr 2026 09:02:03 PM CEST
#
#  ____   __  ____  __
# (  _ \ /. |(  _ \/  )
#  )___/(_  _))___/ )(
# (__)    (_)(__)  (__)
#
# Description:
#

CERTIFICATE_FOLDER=$PWD/conf/certs/
OUT_FOLDER=$PWD/out/
DEPENDENCY=(fzf docker openssl dialog tmux)
DEPLOY=
DOMAIN=

function usage () {
	echo -e "\e[1;31mDeploy b0mb!\e[m" 1>&2
}

function cleanup() {
	echo -e "Cleanup -> \e[36m:)\e[0m"
	rm -rf $PWD/logs/
	rm -rf $PWD/mongo/
	rm -rf $PWD/redis/
	rm -rf $PWD/units/
	rm -rf $PWD/agents/
	rm -rf $PWD/conf/certs/*
	rm -rf $PWD/conf/bloodhound-cli
	rm -rf $PWD/conf/ovpn/ca.crt
	rm -rf $PWD/conf/ovpn/dh.pem
	rm -rf $PWD/conf/ovpn/p4p1.ovpn
	rm -rf $PWD/conf/ovpn/server.crt
	rm -rf $PWD/conf/ovpn/server.key
	rm -rf $PWD/conf/ovpn/ta.key
	exit
}

function setup_certificates() {
	[ ! -d "$CERTIFICATE_FOLDER" ] && mkdir -p $CERTIFICATE_FOLDER

	if [ "$DEPLOY" = "testing" ]; then
		[ -f "$CERTIFICATE_FOLDER/b0mb.key" ] && [ -f "$CERTIFICATE_FOLDER/b0mb.crt" ] && return
		openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
			-keyout $CERTIFICATE_FOLDER/b0mb.key \
			-out $CERTIFICATE_FOLDER/b0mb.crt \
			-subj "/CN=b0mb.local" \
			-addext "subjectAltName=DNS:b0mb.local,DNS:www.b0mb.local,DNS:api.b0mb.local,DNS:stunnel.b0mb.local,DNS:ovpn.b0mb.local"
		sudo trust anchor --store $CERTIFICATE_FOLDER/b0mb.crt
		sudo update-ca-trust
		cp -r "$CERTIFICATE_FOLDER/b0mb.key" "$OUT_FOLDER"
		cp -r "$CERTIFICATE_FOLDER/b0mb.crt" "$OUT_FOLDER"
	else
		timeout 60 python -m http.server 80 -d $PWD/f4k3/ &
		certbot certonly --webroot \
			-w "$PWD/f4k3/" \
			-d "$DOMAIN" -d "www.$DOMAIN" \
			-d "api.$DOMAIN" -d "stunnel.$DOMAIN" -d "ovpn.$DOMAIN" \
			--cert-name "$DOMAIN" \
			--expand \
			--deploy-hook "$PWD/conf/certs.sh"
		sleep 60
		ufw deny 80
		echo -e "Certbot ready -> \e[36m:)\e[0m"
	fi
}

function setup_openvpn() {
	echo -e "Enabling the vpn kernel modules -> \e[36m:)\e[0m"
	if [ "$DEPLOY" = "prod" ]; then
		echo "tun" | sudo tee /etc/modules-load.d/tun.conf
		echo "iptable_nat" | sudo tee /etc/modules-load.d/iptable_nat.conf
	fi
	sudo modprobe tun
	sudo modprobe iptable_nat
}

function patch_files() {
	echo -e "Patching all the config files-> \e[36m:)\e[0m"
	# TODO: patch the docker / nginx config files here
	sed -i "s/b0mb.local/$DOMAIN/g" $PWD/conf/nginx/b0mb.conf
	sed -i "s/b0mb.local/$DOMAIN/g" $PWD/conf/nginx/nginx.conf
	sed -i "s/b0mb.local/$DOMAIN/g" $PWD/docker-compose.yml
}

while getopts "c" o; do
	case "${o}" in
		c)
			cleanup
			;;
		*)
			usage
			;;
	esac
done
shift $((OPTIND-1))

[ ! -d "$OUT_FOLDER" ] && mkdir -p $OUT_FOLDER

while DEPLOY=$(echo -e "prod\ntesting" | fzf --prompt="Deployment: " --height=80% --layout=reverse --border=rounded --margin=20%,30% --padding=1 --header="Deployment mode"); do
	if [ ! -z "$DEPLOY" ]; then
		break
	else
		echo -e "Deployment mode is mandatory -> \e[1;31m:(\e[0m"
	fi
done

if [ "$DEPLOY" = "prod" ]; then
	DOMAIN=$(fzf --prompt="Domain: " --height=80% --layout=reverse --border=rounded --margin="20%,30%" --padding=1 --header="VPS domain" --info=hidden --print-query <<< "")
fi

echo -e "Deploying to: $DEPLOY -> \e[36m:)\e[0m"

echo -e "Starting docker -> \e[36m:)\e[0m"
if [ "$DEPLOY" = "testing" ]; then
	sudo systemctl start docker
else
	systemctl start docker
fi

if [ "$DEPLOY" = "prod" ]; then
	ufw allow 80
	ufw allow 443
fi
[ ! -d "$PWD/f4k3" ] && mkdir -p $PWD/f4k3

echo -e "Deploying certificate for b0mb -> \e[36m:)\e[0m"
setup_certificates

echo -e "Creating the vpn config -> \e[36m:)\e[0m"
setup_openvpn

patch_files

echo -e "Starting the compose -> \e[36m:)\e[0m"
if [ "$DEPLOY" = "testing" ]; then
	sudo docker compose -f $PWD/docker-compose.yml up --build
else
	docker compose -f $PWD/docker-compose.yml up --build -d
	echo -e "Deploying -> \e[36m:)\e[0m"
	echo -e "Please wait 2min so that we can show you the QR code for 2fa...."
	sleep 120
	docker compose logs backend
fi
