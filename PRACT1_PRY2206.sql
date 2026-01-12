--================--
-----CASO 1
--================--

VARIABLE b_nro_cliente NUMBER
VARIABLE b_tramo1 NUMBER
VARIABLE b_tramo2 NUMBER
VARIABLE b_factor1 NUMBER
VARIABLE b_factor2 NUMBER
VARIABLE b_factor3 NUMBER

--------------------------------------------
EXEC :b_nro_cliente := 67;
EXEC :b_tramo1 := 1000000;
EXEC :b_tramo2 := 5000000;
EXEC :b_factor1 := 0.013;
EXEC :b_factor2 := 0.012;
EXEC :b_factor3 := 0.0175;
--------------------------------------------

SET SERVEROUTPUT ON

DECLARE
    v_anio_proceso        NUMBER;
    v_monto_total        NUMBER := 0;
    v_pesos_total        NUMBER := 0;
    v_run_cliente        VARCHAR2(15);
    v_nombre_cliente     VARCHAR2(50);
    v_tipo_cliente       VARCHAR2(30);

BEGIN
    ------------------------------------------------------------
    -- Año anterior (dinámico)
    ------------------------------------------------------------
    v_anio_proceso := EXTRACT(YEAR FROM SYSDATE) - 1;

    ------------------------------------------------------------
    -- Obtener datos del cliente
    ------------------------------------------------------------
    SELECT
        TO_CHAR(numrun) || '-' || dvrun,
        pnombre || ' ' || appaterno || NVL(' ' || apmaterno, ''),
        CASE cod_tipo_cliente
            WHEN 1 THEN 'Trabajadores dependientes'
            WHEN 2 THEN 'Trabajadores independientes'
            ELSE 'Otro'
        END
    INTO
        v_run_cliente,
        v_nombre_cliente,
        v_tipo_cliente
    FROM cliente
    WHERE nro_cliente = :b_nro_cliente;

    ------------------------------------------------------------
    -- Suma de créditos del año anterior
    ------------------------------------------------------------
    SELECT NVL(SUM(monto_credito), 0)
    INTO v_monto_total
    FROM credito_cliente
    WHERE nro_cliente = :b_nro_cliente
      AND EXTRACT(YEAR FROM fecha_solic_cred) = v_anio_proceso;

    ------------------------------------------------------------
    -- Cálculo de pesos según tramo
    ------------------------------------------------------------
    IF v_monto_total < :b_tramo1 THEN
        v_pesos_total := v_monto_total * :b_factor1;
    ELSIF v_monto_total BETWEEN :b_tramo1 AND :b_tramo2 THEN
        v_pesos_total := v_monto_total * :b_factor2;
    ELSE
        v_pesos_total := v_monto_total * :b_factor3;
    END IF;

    ------------------------------------------------------------
    -- Eliminar registro previo
    ------------------------------------------------------------
    DELETE FROM cliente_todosuma
    WHERE nro_cliente = :b_nro_cliente;

    ------------------------------------------------------------
    -- Insertar resultado final (TODOS los NOT NULL)
    ------------------------------------------------------------
    INSERT INTO cliente_todosuma
    (
        nro_cliente,
        run_cliente,
        nombre_cliente,
        tipo_cliente,
        monto_solic_creditos,
        monto_pesos_todosuma
    )
    VALUES
    (
        :b_nro_cliente,
        v_run_cliente,
        v_nombre_cliente,
        v_tipo_cliente,
        v_monto_total,
        v_pesos_total
    );

    COMMIT;

    DBMS_OUTPUT.PUT_LINE('CASO 1 ejecutado correctamente');

END;
/
-----------------------------------------------------------------------
--================--
-----VISUAL DEL CASO 1
--================--

    SELECT
    c.nro_cliente,
    TO_CHAR(c.numrun) || '-' || c.dvrun AS run_cliente,
    c.pnombre || ' ' || c.appaterno || NVL(' ' || c.apmaterno, '') AS nombre_cliente,
    CASE c.cod_tipo_cliente
        WHEN 1 THEN 'Trabajadores dependientes'
        WHEN 2 THEN 'Trabajadores independientes'
    END AS tipo_cliente,
    SUM(cc.monto_credito) AS monto_solic_creditos,
    CASE
        -- Dependientes
        WHEN c.cod_tipo_cliente = 1 THEN
            ROUND(SUM(cc.monto_credito) * 0.12)

        -- Independientes
        WHEN c.cod_tipo_cliente = 2 AND SUM(cc.monto_credito) <= 300000 THEN
            ROUND(SUM(cc.monto_credito) * 0.013)

        WHEN c.cod_tipo_cliente = 2 AND SUM(cc.monto_credito) >= 900000 THEN
            ROUND(SUM(cc.monto_credito) * 0.175)

        ELSE
            ROUND(SUM(cc.monto_credito) * 0.0123)
    END AS monto_pesos_todosuma
FROM cliente c
JOIN credito_cliente cc
    ON cc.nro_cliente = c.nro_cliente
GROUP BY
    c.nro_cliente,
    c.numrun,
    c.dvrun,
    c.pnombre,
    c.appaterno,
    c.apmaterno,
    c.cod_tipo_cliente
ORDER BY c.nro_cliente;

-------------------------------------------------------------------------------------
--================--
-----CASO 2
--================--

VARIABLE b_nro_cliente NUMBER
VARIABLE b_nro_solic_credito NUMBER
VARIABLE b_cant_cuotas NUMBER

--------------------------------------------
EXEC :b_nro_cliente := 67;
EXEC :b_nro_solic_credito := 2001;
EXEC :b_cant_cuotas := 2;
--------------------------------------------

SET SERVEROUTPUT ON

DECLARE
    v_cod_credito        NUMBER;
    v_valor_ultima_cuota NUMBER;
    v_fecha_ult_venc     DATE;
    v_total_creditos     NUMBER;
    v_tasa_interes       NUMBER := 0;
    v_nro_ultima_cuota   NUMBER;
    v_nueva_fecha        DATE;
BEGIN
    ------------------------------------------------------------
    -- Tipo de crédito
    ------------------------------------------------------------
    SELECT cod_credito
    INTO v_cod_credito
    FROM credito_cliente
    WHERE nro_solic_credito = :b_nro_solic_credito;

    ------------------------------------------------------------
    -- Última cuota existente
    ------------------------------------------------------------
    SELECT MAX(nro_cuota)
    INTO v_nro_ultima_cuota
    FROM cuota_credito_cliente
    WHERE nro_solic_credito = :b_nro_solic_credito;

    SELECT fecha_venc_cuota, valor_cuota
    INTO v_fecha_ult_venc, v_valor_ultima_cuota
    FROM cuota_credito_cliente
    WHERE nro_solic_credito = :b_nro_solic_credito
      AND nro_cuota = v_nro_ultima_cuota;

    ------------------------------------------------------------
    -- Tasa según tipo de crédito
    ------------------------------------------------------------
    IF v_cod_credito = 1 THEN -- Hipotecario
        IF :b_cant_cuotas = 1 THEN
            v_tasa_interes := 0;
        ELSE
            v_tasa_interes := 0.005;
        END IF;
    ELSIF v_cod_credito = 2 THEN -- Consumo
        v_tasa_interes := 0.01;
    ELSIF v_cod_credito = 3 THEN -- Automotriz
        v_tasa_interes := 0.02;
    END IF;

    ------------------------------------------------------------
    -- ¿Más de un crédito el año anterior?
    ------------------------------------------------------------
    SELECT COUNT(*)
    INTO v_total_creditos
    FROM credito_cliente
    WHERE nro_cliente = :b_nro_cliente
      AND EXTRACT(YEAR FROM fecha_solic_cred) = EXTRACT(YEAR FROM SYSDATE) - 1;

    ------------------------------------------------------------
    -- Condona última cuota original
    ------------------------------------------------------------
    IF v_total_creditos > 1 THEN
        UPDATE cuota_credito_cliente
        SET monto_pagado     = valor_cuota,
            fecha_pago_cuota = fecha_venc_cuota
        WHERE nro_solic_credito = :b_nro_solic_credito
          AND nro_cuota = v_nro_ultima_cuota;
    END IF;

    ------------------------------------------------------------
    -- Crear nuevas cuotas
    ------------------------------------------------------------
    FOR i IN 1 .. :b_cant_cuotas LOOP
        v_nueva_fecha := ADD_MONTHS(v_fecha_ult_venc, i);

        INSERT INTO cuota_credito_cliente
        (
            nro_solic_credito,
            nro_cuota,
            fecha_venc_cuota,
            valor_cuota,
            fecha_pago_cuota,
            monto_pagado,
            saldo_por_pagar,
            cod_forma_pago
        )
        VALUES
        (
            :b_nro_solic_credito,
            v_nro_ultima_cuota + i,
            v_nueva_fecha,
            ROUND(v_valor_ultima_cuota * (1 + v_tasa_interes)),
            NULL,
            NULL,
            NULL,
            1
        );
    END LOOP;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('CASO 2 ejecutado correctamente');
END;
/
-------------------------------------------------------------------------------------
-================--
-----VISUAL DEL CASO 2
--================--



-----VISUAL 1

SELECT
    nro_solic_credito,
    nro_cuota,
    fecha_venc_cuota,
    valor_cuota,
    fecha_pago_cuota,
    monto_pagado,
    saldo_por_pagar,
    cod_forma_pago
FROM cuota_credito_cliente
WHERE nro_solic_credito = 2004
  AND nro_cuota BETWEEN 17 AND 19
ORDER BY nro_cuota;


-----VISUAL 2

SELECT
    nro_solic_credito,
    nro_cuota,
    fecha_venc_cuota,
    valor_cuota,
    fecha_pago_cuota,
    monto_pagado,
    saldo_por_pagar,
    cod_forma_pago
FROM cuota_credito_cliente
WHERE nro_solic_credito = 3004
  AND nro_cuota BETWEEN 35 AND 37
ORDER BY nro_cuota;



-----VISUAL 3

SELECT
    nro_solic_credito,
    nro_cuota,
    fecha_venc_cuota,
    valor_cuota,
    fecha_pago_cuota,
    monto_pagado,
    saldo_por_pagar,
    cod_forma_pago
FROM cuota_credito_cliente
WHERE nro_solic_credito = 2001
  AND nro_cuota BETWEEN 48 AND 50
ORDER BY nro_cuota;


