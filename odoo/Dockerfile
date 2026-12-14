# Base oficial con versión fija para garantizar reproducibilidad en cualquier PC
FROM odoo:18.0

# Metadatos del proyecto
LABEL maintainer="NikoV"
LABEL description="Imagen adaptada de Odoo 18 Community para gestion de cafeteria/pyme"

# Elevamos privilegios temporalmente para crear carpetas y copiar configuracion del sistema
USER root

# Preparamos directorios y copiamos nuestro archivo de configuracion personalizado
RUN mkdir -p /mnt/extra-addons /etc/odoo
COPY ./config/odoo.conf /etc/odoo/odoo.conf

# Asignamos la propiedad de estos archivos al usuario 'odoo' y restringimos permisos de lectura
RUN chown -R odoo:odoo /mnt/extra-addons /etc/odoo/odoo.conf \
    && chmod 640 /etc/odoo/odoo.conf

# Volvemos al usuario sin privilegios antes de arrancar (buena practica de seguridad)
USER odoo

# Documentamos el puerto estándar que utiliza Odoo internamente
EXPOSE 8069