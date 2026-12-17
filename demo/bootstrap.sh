#!/bin/bash
set -Eeuo pipefail
export DEBIAN_FRONTEND=noninteractive
# Delete the ephemeral root volume on termination, including on install failure.
systemd-run --unit=moodle-expiry --on-active=110min /usr/bin/systemctl poweroff
trap 'echo "DEMO setup stopped at line $LINENO" >/dev/console' ERR
exec > /var/log/moodle-setup.log 2>&1
stage() { echo "DEMO $1" >/dev/console; }
stage packages
token=$(curl -fsS --retry 4 -X PUT http://169.254.169.254/latest/api/token -H 'X-aws-ec2-metadata-token-ttl-seconds: 60')
ip=$(curl -fsS --retry 4 -H "X-aws-ec2-metadata-token: $token" http://169.254.169.254/latest/meta-data/public-ipv4)
unset token
apt-get -o Acquire::Retries=3 update
apt-get -o Acquire::Retries=3 install -y --no-install-recommends apache2 libapache2-mod-php php-cli php-pgsql php-xml php-mbstring php-curl php-zip php-gd php-intl php-soap php-bcmath postgresql python3-venv cron
stage certificate
rm -f /var/www/html/index.html
echo "Moodle demo is starting." > /var/www/html/index.html
systemctl enable --now apache2 postgresql
python3 -m venv /opt/cert
/opt/cert/bin/pip install --no-cache-dir 'certbot>=5.4'
/opt/cert/bin/certbot certonly --non-interactive --webroot -w /var/www/html --preferred-profile shortlived --ip-address "$ip" --cert-name moodledemo --agree-tos --register-unsafely-without-email
stage download
curl --retry 4 -fsSL https://download.moodle.org/download.php/direct/stable405/moodle-latest-405.tgz -o /tmp/moodle.tgz
tar -xzf /tmp/moodle.tgz -C /var/www --no-same-owner
rm -f /tmp/moodle.tgz
cd /var/www/moodle
echo 'max_input_vars=5000' | tee /etc/php/8.3/{apache2,cli}/conf.d/99-moodle.ini
install -d -o www-data -g www-data -m 770 /var/lib/moodledata
stage database
dbpass=$(openssl rand -hex 24)
runuser -u postgres -- psql -v ON_ERROR_STOP=1 <<SQL
CREATE ROLE moodle LOGIN PASSWORD '$dbpass';
CREATE DATABASE moodle OWNER moodle ENCODING 'UTF8' TEMPLATE template0;
SQL
umask 027
cat >config.php <<PHP
<?php
unset(\$CFG);
global \$CFG;
\$CFG = new stdClass();
\$CFG->dbtype = 'pgsql';
\$CFG->dblibrary = 'native';
\$CFG->dbhost = '127.0.0.1';
\$CFG->dbname = 'moodle';
\$CFG->dbuser = 'moodle';
\$CFG->dbpass = '$dbpass';
\$CFG->prefix = 'mdl_';
\$CFG->dboptions = [];
\$CFG->wwwroot = 'https://$ip';
\$CFG->dataroot = '/var/lib/moodledata';
\$CFG->cookiesecure = true;
\$CFG->noemailever = true;
\$CFG->disableupdateautodeploy = true;
\$CFG->disableupdatenotifications = true;
\$CFG->preventexecpath = true;
require_once(__DIR__ . '/lib/setup.php');
PHP
chgrp www-data config.php
unset dbpass
stage install
runuser -u www-data -- php admin/cli/install_database.php --agree-license --fullname='Cloud Classroom' --shortname='Cloud Classroom' --adminuser=admin --adminpass="$(openssl rand -hex 24)Aa1!" --adminemail=admin@example.invalid
stage content
cat >/tmp/classroom.php <<'PHP'
<?php
define('CLI_SCRIPT', true);
require('/var/www/moodle/config.php');
require_once($CFG->dirroot.'/course/lib.php');
require_once($CFG->dirroot.'/course/modlib.php');
\core\session\manager::set_user(get_admin());
set_config('guestloginbutton', 1);
set_config('autologinguests', 1);
set_config('registerauth', '');
set_config('frontpage', '0');
set_config('frontpageloggedin', '0');
set_config('frontpagecourselimit', 10);
set_config('theme', 'boost');
set_config('brandcolor', '#006758', 'theme_boost');
$cat = $DB->get_field_sql("SELECT MIN(id) FROM {course_categories}");
$course=create_course((object)[
 'category'=>$cat, 'fullname'=>'AWS fundamentals · A Moodle deployment', 'shortname'=>'AWS101',
 'visible'=>1, 'format'=>'topics', 'numsections'=>1, 'summaryformat'=>FORMAT_HTML,
 'summary'=>'<p><strong>Guest lesson · 5 minutes</strong></p><p>Explore how one server delivers this classroom, then compare it with a scalable AWS design. Open the course without an account. This temporary demo uses sample content only.</p>'
]);
$guest=enrol_get_plugin('guest');
$existing=$DB->get_record('enrol',['courseid'=>$course->id,'enrol'=>'guest']);
if ($existing) {
    $guest->update_status($existing, ENROL_INSTANCE_ENABLED);
} else {
    $guest->add_instance($course,['status'=>ENROL_INSTANCE_ENABLED,'password'=>'']);
}
echo 'DEMO course '.$course->id.PHP_EOL;
$lessons=[
 'Follow a request'=>'<p>Your browser connects over HTTPS to Apache on one EC2 instance in Stockholm. Moodle runs in PHP. PostgreSQL on the same host stores the course text. Moodle stores uploaded files on the encrypted root volume.</p><p><strong>Think about failure.</strong> If this machine disappears, what remains?</p><p>In this temporary classroom the database and course files disappear with the instance. The deployment template can rebuild the lesson.</p>',
 'Design for replacement'=>'<p>In a larger installation a load balancer sends each request to a healthy Moodle server. EFS holds shared files and RDS holds the database. Replacement nodes can then use the same content.</p><p><strong>Trade-off.</strong> A second node improves availability but creates coordination work. The full project uses a shared installation lock so only one node initializes the database.</p>',
 'Check your understanding'=>'<p>Two servers have the same database. A file uploaded through server A is missing when a student visits server B. Where should you look first?</p><details><summary>Show explanation</summary><p>Check that both servers mount the same Moodle data directory. Sharing the database alone does not share uploaded files.</p></details><p><a href="https://github.com/Zwekhant2/Moodle-Iac">Explore the CloudFormation project</a></p>'
];
foreach ($lessons as $name=>$content) {
    $page=(object)['course'=>$course->id,'module'=>$DB->get_field('modules','id',['name'=>'page'],MUST_EXIST),
        'modulename'=>'page','section'=>0,'visible'=>1,'name'=>$name,'intro'=>'','introformat'=>FORMAT_HTML,
        'content'=>$content,'contentformat'=>FORMAT_HTML, 'display'=>5,'printheading'=>1,
        'printintro'=>0,'printlastmodified'=>0,'groupmode'=>0,'groupingid'=>0];
    add_moduleinfo($page,$course);
}
PHP
chmod 644 /tmp/classroom.php
runuser -u www-data -- php /tmp/classroom.php > /tmp/lesson.log 2>&1 || stage 'sample pages incomplete'
grep '^DEMO course [0-9]' /tmp/lesson.log >/dev/console || true
stage apache
umask 022
a2enmod ssl headers
cat >/etc/apache2/sites-available/classroom.conf <<APACHE
<VirtualHost *:80>
    ServerName $ip
    Redirect permanent / https://$ip/
</VirtualHost>
<VirtualHost *:443>
    ServerName $ip
    DocumentRoot /var/www/moodle
    SSLEngine on
    SSLCertificateFile /etc/letsencrypt/live/moodledemo/fullchain.pem
    SSLCertificateKeyFile /etc/letsencrypt/live/moodledemo/privkey.pem
    Header always set X-Robots-Tag "noindex, nofollow"
    <Directory /var/www/moodle>
        AllowOverride None
        Options -Indexes
        Require all granted
    </Directory>
    <Files "config.php">
        Require all denied
    </Files>
</VirtualHost>
APACHE
a2dissite 000-default
a2ensite classroom
apachectl configtest
systemctl restart apache2
echo '* * * * * www-data /usr/bin/php /var/www/moodle/admin/cli/cron.php >/dev/null' >/etc/cron.d/moodle
curl -fsSL --max-time 30 --connect-to "$ip:443:127.0.0.1:443" "https://$ip/login/index.php" -o /tmp/login.html
grep -q 'name="username"' /tmp/login.html
stage 'login verified'
