BEGIN;

CREATE UNIQUE INDEX IF NOT EXISTS usuarios_auth_id_unico
    ON public.usuarios (auth_id)
    WHERE auth_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.crear_perfil_desde_auth()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    metadatos jsonb := COALESCE(NEW.raw_user_meta_data, '{}'::jsonb);
    nombre_perfil text := NULLIF(BTRIM(COALESCE(metadatos ->> 'nombre', '')), '');
    escuela_perfil text := NULLIF(BTRIM(COALESCE(metadatos ->> 'escuela', '')), '');
    grupo_perfil text := NULLIF(BTRIM(COALESCE(metadatos ->> 'grupo', '')), '');
    filas_afectadas integer;
BEGIN
    IF metadatos ->> 'rol' IS DISTINCT FROM 'docente' THEN
        RETURN NEW;
    END IF;

    INSERT INTO public.usuarios AS perfil (auth_id, correo, nombre, rol, escuela, grupo)
    VALUES (NEW.id, NEW.email, COALESCE(nombre_perfil, 'Docente'), 'docente', escuela_perfil, grupo_perfil)
    ON CONFLICT ON CONSTRAINT usuarios_correo_key
    DO UPDATE SET
        auth_id = EXCLUDED.auth_id,
        correo = EXCLUDED.correo,
        nombre = EXCLUDED.nombre,
        escuela = EXCLUDED.escuela,
        grupo = EXCLUDED.grupo
    WHERE perfil.rol = 'docente'
      AND (perfil.auth_id IS NULL OR perfil.auth_id = EXCLUDED.auth_id);

    GET DIAGNOSTICS filas_afectadas = ROW_COUNT;
    IF filas_afectadas = 0 THEN
        RAISE EXCEPTION 'El correo ya está asociado a otro perfil de usuario.';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS al_crear_usuario_auth ON auth.users;
CREATE TRIGGER al_crear_usuario_auth
    AFTER INSERT ON auth.users
    FOR EACH ROW
    EXECUTE FUNCTION public.crear_perfil_desde_auth();

COMMIT;
