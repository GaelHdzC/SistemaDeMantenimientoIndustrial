from functools import wraps
from django.contrib.auth.hashers import check_password, make_password
from django.http import HttpResponse
from django.shortcuts import redirect, render
import pyodbc

MAX_INT_SQL = 2147483647

CONN_STR = (
    "DRIVER={ODBC Driver 18 for SQL Server};"
    "SERVER=localhost\\SQLEXPRESS;"
    "DATABASE=MantenimientoIndustria;"
    "Trusted_Connection=yes;"
    "TrustServerCertificate=yes;"
)

USUARIOS_SISTEMA = {
    "carlos.mendez@planta.com": {
        "nombre": "Carlos Méndez",
        "rol": "Administrador",
        "id_tecnico": None,
        "password_hash": make_password("admin123"),
    },
    "laura.rios@planta.com": {
        "nombre": "Laura Ríos",
        "rol": "Supervisor",
        "id_tecnico": None,
        "password_hash": make_password("sup123"),
    },
    "jose.perez@planta.com": {
        "nombre": "José Pérez",
        "rol": "Tecnico",
        "id_tecnico": 3,
        "password_hash": make_password("tec123"),
    },
    "ana.lopez@planta.com": {
        "nombre": "Ana López",
        "rol": "Tecnico",
        "id_tecnico": 4,
        "password_hash": make_password("tec123"),
    },
}


def get_conn():
    return pyodbc.connect(CONN_STR)


def convertir_entero_seguro(valor_raw, nombre_campo, permitir_cero=False):
    texto = (valor_raw or "").strip()
    if not texto:
        raise ValueError(f"El campo '{nombre_campo}' es obligatorio.")
    try:
        numero = int(texto)
    except (ValueError, OverflowError):
        raise OverflowError(
            f"'{nombre_campo}' tiene un valor inválido o demasiado grande para entero SQL (máx. {MAX_INT_SQL})."
        )

    minimo = 0 if permitir_cero else 1
    if numero < minimo or numero > MAX_INT_SQL:
        raise OverflowError(
            f"'{nombre_campo}' debe estar entre {minimo} y {MAX_INT_SQL}."
        )
    return numero


def rol_requerido(*roles_permitidos):
    def decorador(vista):
        @wraps(vista)
        def envoltura(request, *args, **kwargs):
            if "rol" not in request.session:
                return redirect("login")
            if request.session.get("rol") not in roles_permitidos:
                return HttpResponse("Acceso denegado: tu rol no tiene permiso para esta acción.", status=403)
            return vista(request, *args, **kwargs)
        return envoltura
    return decorador


def login_view(request):
    mensaje = ""
    mensaje_tipo = "error"
    tab_activa = "login"
    correo_previo = ""

    if request.method == "POST":
        modo = request.POST.get("modo", "login")

        if modo == "registro":
            tab_activa = "registro"
            nombre = request.POST.get("nombre", "").strip()
            correo = request.POST.get("correo", "").strip().lower()
            password = request.POST.get("password", "")
            rol = request.POST.get("rol", "Tecnico").strip()
            id_tecnico_raw = request.POST.get("id_tecnico", "").strip()

            if rol not in ("Administrador", "Supervisor", "Tecnico"):
                rol = "Tecnico"

            id_tecnico = None
            if rol == "Tecnico" and id_tecnico_raw.isdigit():
                val_tec = int(id_tecnico_raw)
                if 1 <= val_tec <= MAX_INT_SQL:
                    id_tecnico = val_tec

            if not nombre or not correo or not password:
                mensaje = "Completa nombre, correo y contraseña para registrarte."
            elif correo in USUARIOS_SISTEMA:
                mensaje = "Ese correo ya está registrado. Intenta iniciar sesión."
            else:
                USUARIOS_SISTEMA[correo] = {
                    "nombre": nombre,
                    "rol": rol,
                    "id_tecnico": id_tecnico,
                    "password_hash": make_password(password),
                }
                tab_activa = "login"
                correo_previo = correo
                mensaje = "Cuenta registrada correctamente. Ya puedes iniciar sesión."
                mensaje_tipo = "exito"
        else:
            tab_activa = "login"
            correo = request.POST.get("correo", "").strip().lower()
            password = request.POST.get("password", "")
            correo_previo = correo
            usuario = USUARIOS_SISTEMA.get(correo)

            if usuario and check_password(password, usuario["password_hash"]):
                request.session["correo"] = correo
                request.session["nombre"] = usuario["nombre"]
                request.session["rol"] = usuario["rol"]
                request.session["id_tecnico"] = usuario.get("id_tecnico")
                return redirect("panel")
            mensaje = "Correo o contraseña incorrectos."

    return render(request, "mantenimiento/login.html", {
        "mensaje": mensaje,
        "mensaje_tipo": mensaje_tipo,
        "tab_activa": tab_activa,
        "correo_previo": correo_previo,
    })


def logout_view(request):
    request.session.flush()
    return redirect("login")


def panel_view(request):
    if "rol" not in request.session:
        return redirect("login")

    rol = request.session.get("rol")
    id_tecnico = request.session.get("id_tecnico")

    conn = None
    try:
        conn = get_conn()
        cursor = conn.cursor()
        if rol == "Tecnico" and id_tecnico is not None:
            cursor.execute(
                "SELECT IdOrden, Folio, IdEquipo, IdTecnico, Estado, Prioridad FROM Ordenes WHERE IdTecnico = ?",
                (id_tecnico,)
            )
        else:
            cursor.execute("SELECT IdOrden, Folio, IdEquipo, IdTecnico, Estado, Prioridad FROM Ordenes")
        ordenes = cursor.fetchall()
    except pyodbc.Error as exc:
        ordenes = []
    finally:
        if conn is not None:
            conn.close()

    total_ordenes = 0
    ordenes_abiertas = 0
    ordenes_asignadas = 0
    ordenes_cerradas = 0

    for o in ordenes:
        total_ordenes += 1
        estado = o[4]
        if estado == "Abierta":
            ordenes_abiertas += 1
        elif estado == "Asignada":
            ordenes_asignadas += 1
        elif estado == "Cerrada":
            ordenes_cerradas += 1

    return render(request, "mantenimiento/panel.html", {
        "nombre": request.session.get("nombre"),
        "rol": rol,
        "ordenes": ordenes,
        "total_ordenes": total_ordenes,
        "ordenes_abiertas": ordenes_abiertas,
        "ordenes_asignadas": ordenes_asignadas,
        "ordenes_cerradas": ordenes_cerradas,
    })


@rol_requerido("Administrador", "Supervisor")
def abrir_orden_view(request):
    error = None
    if request.method == "POST":
        conn = None
        try:
            id_orden = convertir_entero_seguro(request.POST.get("id_orden"), "ID Orden")
            id_equipo = convertir_entero_seguro(request.POST.get("id_equipo"), "ID Equipo")
            prioridad = convertir_entero_seguro(request.POST.get("prioridad"), "Prioridad")

            conn = get_conn()
            cursor = conn.cursor()
            cursor.execute(
                "EXEC AbrirOrden @IdOrden=?, @IdEquipo=?, @Prioridad=?",
                (id_orden, id_equipo, prioridad)
            )
            conn.commit()
            return redirect("panel")
        except (OverflowError, ValueError) as exc:
            error = f"Error de validación: {exc}"
        except pyodbc.Error as exc:
            if conn is not None:
                try:
                    conn.rollback()
                except pyodbc.Error:
                    pass
            error = f"Error en SQL Server al abrir orden: {exc}"
        finally:
            if conn is not None:
                conn.close()

    return render(request, "mantenimiento/abrir_orden.html", {"error": error})


@rol_requerido("Administrador", "Supervisor")
def asignar_tecnico_view(request):
    error = None
    if request.method == "POST":
        conn = None
        try:
            id_orden = convertir_entero_seguro(request.POST.get("id_orden"), "ID Orden")
            id_tecnico = convertir_entero_seguro(request.POST.get("id_tecnico"), "ID Técnico")

            conn = get_conn()
            cursor = conn.cursor()
            cursor.execute(
                "EXEC AsignarTecnico @IdOrden=?, @IdTecnico=?",
                (id_orden, id_tecnico)
            )
            conn.commit()
            return redirect("panel")
        except (OverflowError, ValueError) as exc:
            error = f"Error de validación: {exc}"
        except pyodbc.Error as exc:
            if conn is not None:
                try:
                    conn.rollback()
                except pyodbc.Error:
                    pass
            error = f"Error en SQL Server al asignar técnico: {exc}"
        finally:
            if conn is not None:
                conn.close()

    return render(request, "mantenimiento/asignar_tecnico.html", {"error": error})


@rol_requerido("Administrador", "Tecnico")
def cerrar_orden_view(request):
    error = None
    if request.method == "POST":
        conn = None
        try:
            id_orden = convertir_entero_seguro(request.POST.get("id_orden"), "ID Orden")
            id_intervencion = convertir_entero_seguro(request.POST.get("id_intervencion"), "ID Intervención")
            id_consumo = convertir_entero_seguro(request.POST.get("id_consumo"), "ID Consumo")
            id_repuesto = convertir_entero_seguro(request.POST.get("id_repuesto"), "ID Repuesto")
            cantidad = convertir_entero_seguro(request.POST.get("cantidad"), "Cantidad")
            diagnostico = (request.POST.get("diagnostico") or "").strip()
            nota = (request.POST.get("nota") or "").strip()

            conn = get_conn()
            cursor = conn.cursor()
            cursor.execute(
                "EXEC CerrarOrdenCompleta @IdOrden=?, @IdIntervencion=?, @IdConsumo=?, @IdRepuesto=?, @Cantidad=?, @DiagnosticoTexto=?, @NotaTexto=?",
                (id_orden, id_intervencion, id_consumo, id_repuesto, cantidad, diagnostico, nota)
            )
            conn.commit()
            return redirect("panel")
        except (OverflowError, ValueError) as exc:
            error = f"Error de validación: {exc}"
        except pyodbc.Error as exc:
            if conn is not None:
                try:
                    conn.rollback()
                except pyodbc.Error:
                    pass
            error = f"Error en SQL Server al cerrar orden: {exc}"
        finally:
            if conn is not None:
                conn.close()

    return render(request, "mantenimiento/cerrar_orden.html", {"error": error})


@rol_requerido("Administrador", "Supervisor")
def notas_descifradas_view(request):
    error = None
    filas = []
    conn = None
    try:
        id_intervencion = convertir_entero_seguro(
            request.GET.get("id_intervencion", "1"), "ID Intervención"
        )
        conn = get_conn()
        cursor = conn.cursor()
        cursor.execute("EXEC ConsultarNotasDescifradas @IdIntervencion=?", (id_intervencion,))
        filas = cursor.fetchall()
    except (OverflowError, ValueError) as exc:
        id_intervencion = 1
        error = f"Error de validación: {exc}"
    except pyodbc.Error as exc:
        id_intervencion = 1
        error = f"Error en SQL Server al consultar notas: {exc}"
    finally:
        if conn is not None:
            conn.close()

    return render(
        request,
        "mantenimiento/notas.html",
        {"filas": filas, "id_intervencion": id_intervencion, "error": error},
    )


@rol_requerido("Administrador", "Supervisor")
def reportes_view(request):
    error = None
    historial = []
    conteo_fallas = []