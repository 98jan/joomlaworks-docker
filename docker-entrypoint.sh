#!/bin/sh
set -e

# Code nur beim ersten Start ins leere Volume kopieren.
# Danach gehört der Code dem Volume; Joomla-Updates laufen über Joomla Update.
if [ ! -e /var/www/html/index.php ]; then
  echo "Initialisiere Joomla 3.x UTD in /var/www/html ..."
  cp -a /usr/src/joomla/. /var/www/html/
  chown -R www-data:www-data /var/www/html
fi

exec "$@"
