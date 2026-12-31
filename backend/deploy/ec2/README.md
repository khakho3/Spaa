# Deploy the Spa game server to AWS EC2

This guide runs the existing Socket.IO server on Amazon Linux 2023, then places Nginx and a Let's Encrypt certificate in front of it. The browser client must use HTTPS so Socket.IO can connect with secure WebSockets.

## Free-plan limits

Use the AWS Free plan and choose an instance type that the EC2 launch page explicitly marks **Free tier eligible**. AWS currently lists `t3.micro` among eligible types, but the offer is time-limited: the Free plan ends after six months or when its credits are exhausted, whichever comes first. A Free plan account is suspended at the end of that period unless upgraded. Check the AWS Free Tier and billing dashboard before launch and keep usage alerts enabled. AWS also lists 750 hours of EC2 public IPv4 use per month at no charge for eligible Free Tier customers; keep to one instance and one public IPv4 address.

## 1. Create the EC2 instance

In the [EC2 console](https://console.aws.amazon.com/ec2/home):

1. Choose **Launch instance** and name it `ghanaian-spa-game-server`.
2. Select **Amazon Linux 2023**, 64-bit x86, and an instance type the console marks **Free tier eligible** (for example, `t3.micro` where available).
3. Create and download a key pair. Keep the `.pem` private; never upload it to this project or share it in chat.
4. In the security group, add inbound rules:
   - SSH, TCP 22, source **My IP** only.
   - HTTP, TCP 80, source `0.0.0.0/0` and `::/0`.
   - HTTPS, TCP 443, source `0.0.0.0/0` and `::/0`.
   - Do **not** open TCP 3000 to the internet; Nginx proxies HTTPS traffic to the Node process.
5. Keep the default small eligible EBS volume and avoid paid add-ons. Do not allocate an Elastic IP for this free setup.

After launch, copy the instance's public IPv4 address from the EC2 console.

## 2. Create the free HTTPS hostname

1. Sign in at [DuckDNS](https://www.duckdns.org/) and create a free subdomain, for example `my-spa-game.duckdns.org`.
2. In DuckDNS, set that subdomain's IPv4 address to the EC2 public IPv4 address.
3. Wait until the hostname resolves to that address. If you stop and start the EC2 instance later, AWS can assign a different public IPv4 address; update DuckDNS before testing again.

## 3. Upload the backend bundle

The workspace-root file `aws-ec2-backend.zip` contains the server source, lockfile, and deployment templates. It deliberately excludes `.env`, `node_modules`, and build output. The bundle goes out of date whenever the server changes, so make a new one first:

```powershell
cd backend
tar.exe -a -c -f ..\aws-ec2-backend.zip src deploy package.json package-lock.json tsconfig.json
cd ..
```

From PowerShell in the project workspace, replace the key path and IP with your own values:

```powershell
scp -i "$env:USERPROFILE\Downloads\ghanaian-spa-game-server.pem" .\aws-ec2-backend.zip ec2-user@YOUR_EC2_PUBLIC_IP:/home/ec2-user/
ssh -i "$env:USERPROFILE\Downloads\ghanaian-spa-game-server.pem" ec2-user@YOUR_EC2_PUBLIC_IP
```

## 4. Install and build the server

Run these commands in the EC2 SSH session:

```bash
sudo dnf update -y
sudo dnf install -y nodejs22 nginx certbot python3-certbot-nginx unzip
sudo mkdir -p /opt/ghanaian-spa/backend
sudo chown ec2-user:ec2-user /opt/ghanaian-spa/backend
sudo unzip -o /home/ec2-user/aws-ec2-backend.zip -d /opt/ghanaian-spa/backend
cd /opt/ghanaian-spa/backend
npm ci --include=dev
npm run build
npm prune --omit=dev
sudo useradd --system --no-create-home --shell /sbin/nologin spa-game
sudo chown -R spa-game:spa-game /opt/ghanaian-spa/backend
```

Create the production environment file. Use the same Supabase project URL and **publishable** key as the app; never use a Supabase secret or service-role key here.

```bash
sudo tee /etc/ghanaian-spa-game.env >/dev/null <<'EOF'
PORT=3000
NODE_ENV=production
SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co
SUPABASE_PUBLISHABLE_KEY=sb_publishable_YOUR_KEY
CORS_ORIGINS=https://ghanaian-spa-card-game.vercel.app,https://ghanaian-spa-card-game.netlify.app
EOF
sudo chmod 600 /etc/ghanaian-spa-game.env
```

Install and start the system service:

```bash
sudo cp /opt/ghanaian-spa/backend/deploy/ec2/ghanaian-spa.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now ghanaian-spa
curl http://127.0.0.1:3000/health
```

The health request should return JSON with `"status":"ok"`.

## 5. Configure Nginx and HTTPS

Replace `YOUR_DUCKDNS_HOSTNAME` with the exact hostname created in DuckDNS:

```bash
sudo cp /opt/ghanaian-spa/backend/deploy/ec2/ghanaian-spa.nginx.conf /etc/nginx/conf.d/ghanaian-spa.conf
sudo sed -i 's/YOUR_DUCKDNS_HOSTNAME/my-spa-game.duckdns.org/g' /etc/nginx/conf.d/ghanaian-spa.conf
sudo nginx -t
sudo systemctl enable --now nginx
sudo certbot --nginx -d my-spa-game.duckdns.org --redirect --agree-tos --non-interactive -m YOUR_EMAIL_ADDRESS
sudo systemctl enable --now certbot-renew.timer
```

Replace the example hostname and email in the commands. Confirm `https://my-spa-game.duckdns.org/health` returns the health JSON. The Nginx template forwards Socket.IO WebSocket upgrade headers.

## 6. Connect the website

In the Vercel project, open **Settings → Environment Variables** and set `NEXT_PUBLIC_GAME_SERVER_URL` to `https://my-spa-game.duckdns.org` for Production. Publish the website again, as its [README](../../../ios_web/README.md) explains, so the URL is included in its client bundle. The server only accepts browsers from the addresses in `CORS_ORIGINS`. The web client and Android app can then connect to the same backend.

## 7. Update a server that is already running

The new version is installed next to the old one, so the game is offline for only a few seconds. The switch ends the matches being played. The website and the Android app can be updated before or after the server.

Build the server on your computer, because the small instance has little memory for it. In PowerShell, in the project workspace:

```powershell
cd backend
npm test
npm run build
tar.exe -a -c -f ..\aws-ec2-backend.zip dist src deploy package.json package-lock.json tsconfig.json
cd ..
```

Upload the file and sign in as in step 3. Then, in the EC2 SSH session, install the new version beside the old one:

```bash
N=/opt/ghanaian-spa/backend-new
sudo install -d -o ec2-user -g ec2-user $N
unzip -q /home/ec2-user/aws-ec2-backend.zip -d $N
cd $N
npm ci --omit=dev
sudo chown -R spa-game:spa-game $N
sudo chmod -R u=rwX,go=rX $N
ss -Htn state established '( sport = :3000 )' | wc -l
```

The last line counts the people connected; at 0, nobody loses a match. Switch over:

```bash
cd /opt/ghanaian-spa
sudo systemctl stop ghanaian-spa
sudo mv backend backend-old-$(date +%Y%m%d)
sudo mv backend-new backend
sudo cp backend/deploy/ec2/ghanaian-spa.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl start ghanaian-spa
curl http://127.0.0.1:3000/health
sudo journalctl -u ghanaian-spa -n 5 --no-pager
```

The log should say `Player records are saved in /var/lib/ghanaian-spa/players.json`. If it says they cannot be saved, the service file was not copied or `daemon-reload` was skipped.

To go back, stop the service, move the `backend-old-…` folder back to `backend`, and start it again. Player records are kept outside these folders and stay as they are.

To let the website connect from another address, change the `CORS_ORIGINS` line and restart:

```bash
sudo sed -i 's#^CORS_ORIGINS=.*#CORS_ORIGINS=https://ghanaian-spa-card-game.vercel.app,https://ghanaian-spa-card-game.netlify.app#' /etc/ghanaian-spa-game.env
sudo systemctl restart ghanaian-spa
```

## Operations and limitations

- Room state is kept in process memory. A server restart ends active rooms; persistent match recovery is not implemented.
- Player records and friends lists are kept in `players.json` and `friends.json` in `/var/lib/ghanaian-spa`. They survive restarts and updates, but not the loss of the instance. Copy both files somewhere else now and then.
- Keep SSH restricted to **My IP**, and only expose ports 80 and 443 publicly. Never expose port 3000.
- A stopped instance may receive a new public IPv4 address; refresh the DuckDNS record before restarting the game.
- This is a small free-plan prototype. Free-plan credits and duration are limited, the instance has limited memory/CPU, and AWS suspends Free plan accounts when their Free plan ends. Monitor the AWS Free Tier and Cost and Usage pages.
