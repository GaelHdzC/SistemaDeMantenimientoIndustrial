from django.urls import path
from . import views

urlpatterns = [
    path("login/", views.login_view, name="login"),
    path("logout/", views.logout_view, name="logout"),
    path("", views.panel_view, name="panel"),
    path("abrir/", views.abrir_orden_view, name="abrir_orden"),
    path("asignar/", views.asignar_tecnico_view, name="asignar_tecnico"),
    path("cerrar/", views.cerrar_orden_view, name="cerrar_orden"),
    path("notas/", views.notas_descifradas_view, name="notas_descifradas"),
    path("reportes/", views.reportes_view, name="reportes"),
]