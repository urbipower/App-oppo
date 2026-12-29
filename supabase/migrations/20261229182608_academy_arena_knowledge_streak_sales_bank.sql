-- Original sales and competitive objection cases, practice/competitive channels kept distinct.
insert into academy_question_private.applied_case_v1(key,topic,difficulty,subtopic,practice_prompt,competitive_prompt,options,feedback) values
('sales-v2-replacement','Venta',1,'sale-needs','El cliente dice: «Mi celular ya no me sirve». ¿Cuál es tu primera pregunta?','Un comprador quiere renovar su equipo, pero no explica por qué. ¿Cómo abres la conversación?','["¿Qué problema tienes con el actual y qué haces más durante el día?", "¿Qué color prefieres para el nuevo equipo?", "¿Qué promoción viste antes de venir?", "¿Qué precio tiene el modelo que usas ahora?"]'::jsonb,'Primero identifica uso y dolor; después selecciona el producto.'),
('sales-v2-work','Venta',1,'sale-needs','Una repartidora necesita usar mapas y mensajes todo el día. ¿Qué debes averiguar?','Un cliente trabaja fuera de casa con navegación y mensajería. ¿Qué exploras antes de recomendar?','["Cuánto tiempo pasa fuera, acceso a carga y apps que utiliza.", "Qué cámara frontal considera atractiva.", "Cuál marca vieron sus compañeros.", "Qué teléfono tiene más almacenamiento en exhibición."]'::jsonb,'La autonomía y conectividad se vinculan al trabajo real.'),
('sales-v2-trial','Venta',1,'sale-close','Después de probar una función, el cliente dice que resuelve su problema. ¿Cómo avanzas?','El comprador confirma que el equipo le sirve y conoce las condiciones. ¿Cuál es el siguiente paso?','["Confirmar si desea llevarlo y ofrecer ayuda para concluir la compra.", "Mostrar otros cinco modelos por si cambia de opinión.", "Repetir toda la ficha técnica antes de preguntar.", "Esperar sin plantear el siguiente paso."]'::jsonb,'Si la necesidad está cubierta, pide el cierre de forma natural.'),
('sales-v2-budget','Venta',1,'sale-price','Una persona tiene presupuesto definido. ¿Qué haces?','El comprador quiere respetar su presupuesto y mejorar el uso diario. ¿Qué recomiendas?','["Presentar opciones dentro del presupuesto que cubran sus prioridades.", "Mostrar solo el equipo más costoso para establecer referencia.", "Elegir el de menor precio sin revisar necesidades.", "Dejar para el final las condiciones de pago."]'::jsonb,'Presupuesto y necesidades determinan el valor, no el precio aislado.'),
('sales-v2-uncertain','Venta',1,'sale-objection','El cliente dice que necesita pensarlo. ¿Qué pregunta es útil?','Antes de salir, una persona duda entre dos equipos. ¿Cómo descubres su objeción?','["¿Hay algo específico que todavía te genere duda?", "¿Por qué no lo compras si está en promoción?", "¿Te enseño todos los accesorios disponibles?", "¿Quieres que te dé tiempo sin revisar nada más?"]'::jsonb,'Una pregunta abierta descubre la objeción real sin presionar.'),
('sales-v2-feature','Venta',1,'sale-benefit','El teléfono tiene una función de estabilización compatible. ¿Cómo la conviertes en beneficio?','El usuario graba a su familia caminando. ¿Cómo explicas el valor de la estabilización?','["Le muestras cómo ayuda a reducir movimientos visibles al grabar.", "Le dices que todas sus tomas quedarán perfectas.", "Mencionas solamente el nombre técnico de la función.", "Comparas únicamente el peso de los equipos."]'::jsonb,'Una demostración concreta traduce la característica en experiencia.'),
('sales-v2-model','Competencia',1,'comp-compare','El cliente compara OPPO y otro teléfono de nombre parecido. ¿Qué verificas?','Dos vitrinas muestran modelos con nombres similares. ¿Qué necesitas para comparar bien?','["Modelo exacto, versión y condiciones de cada oferta.", "La familia comercial de cada marca solamente.", "El precio de lanzamiento de ambos equipos.", "La cantidad de teléfonos que hay en vitrina."]'::jsonb,'Compara variantes equivalentes y datos comprobados.'),
('sales-v2-advantage','Competencia',1,'comp-evidence','La ficha confirma una ventaja de un OPPO frente a otro modelo. ¿Cómo la explicas?','Existe una diferencia técnica verificada favorable a OPPO. ¿Qué argumento tiene más valor?','["Relacionar esa ventaja con lo que necesita el cliente y demostrarla si es posible.", "Recitar todas las especificaciones del OPPO sin ordenar prioridades.", "Afirmar que la marca rival es inferior en todo.", "Repetir el precio para evitar la comparación."]'::jsonb,'Una ventaja comprobada solo es relevante cuando resuelve una necesidad.'),
('sales-v2-brand-loyal','Competencia',1,'comp-brand','El comprador siempre ha usado otra marca. ¿Qué le preguntas?','Una persona entra buscando su marca habitual. ¿Cómo exploras una opción OPPO?','["Qué le gusta de su equipo actual y qué le gustaría mejorar.", "Si conoce todas las campañas de OPPO.", "Si está dispuesto a abandonar su marca de inmediato.", "Cuánto pagó por el equipo más antiguo."]'::jsonb,'Reconoce su preferencia y descubre una oportunidad real.'),
('sales-v2-camera','Competencia',1,'comp-camera','Dos marcas muestran cámaras con distintos megapíxeles. ¿Cómo comparas?','Un cliente cree que más megapíxeles siempre significan mejores fotos. ¿Qué haces?','["Probar escenas similares y comparar resultados adecuados a su uso.", "Elegir únicamente la cifra más alta de megapíxeles.", "Comparar fotos tomadas con iluminaciones diferentes.", "Decidir por el tamaño visual del módulo de cámara."]'::jsonb,'La calidad depende del resultado y las condiciones, no de una cifra aislada.'),
('sales-v2-video','Equipos',1,'eq-storage','Alguien graba muchos videos y no quiere borrar sus archivos. ¿Qué beneficio explicas?','Una clienta necesita guardar recuerdos y aplicaciones sin quedarse pronto sin espacio. ¿Qué buscas?','["Almacenamiento adecuado para sus archivos y usos previstos.", "La cifra de RAM más alta aunque el espacio de archivos sea menor.", "La pantalla más grande sin consultar capacidad.", "El procesador más nuevo sin revisar memoria interna."]'::jsonb,'El almacenamiento guarda archivos; RAM y almacenamiento tienen funciones diferentes.'),
('sales-v2-transfer','ColorOS',1,'color-transfer','Una persona teme perder sus contactos al cambiar de equipo. ¿Cómo la tranquilizas?','El usuario duda en comprar porque le preocupa migrar sus datos. ¿Qué opción ofreces?','["Revisar respaldo y compatibilidad y mostrar una transferencia segura.", "Garantizar que toda app transferirá sus datos automáticamente.", "Pedir su contraseña antes de explicar el procedimiento.", "Sugerir borrar el equipo anterior primero."]'::jsonb,'Resuelve la barrera de cambio con un plan verificable y consentimiento.'),
('sales-v2-two-priorities','Venta',2,'sale-needs','Un comprador quiere buena cámara y larga autonomía. Su presupuesto es limitado. ¿Qué haces?','La persona menciona cámara y batería, pero debe elegir una opción ajustada. ¿Qué pregunta reduce la incertidumbre?','["Cuál uso es imprescindible y cuál admite un compromiso.", "Si está dispuesto a subir el presupuesto antes de hablar de uso.", "Qué equipo de la vitrina le gusta por fuera.", "Cuál promoción tiene mayor descuento sin revisar prioridades."]'::jsonb,'Ordenar necesidades permite justificar compromisos.'),
('sales-v2-trial-close','Venta',2,'sale-close','El cliente probó dos equipos; prefiere uno pero todavía no decide. ¿Cómo cierras?','Un comprador confirma que una opción cubre sus necesidades y conoce el precio. ¿Qué cierre es apropiado?','["Resumir sus motivos de elección y preguntar si desea concretar.", "Cambiar a otro modelo para prolongar la demostración.", "Ofrecer un descuento sin confirmar su disponibilidad.", "Dejar de hablar de la compra aunque ya mostró interés."]'::jsonb,'El cierre consultivo confirma valor y solicita una decisión.'),
('sales-v2-price','Venta',2,'sale-objection','El cliente dice que otro teléfono cuesta menos. ¿Qué respuesta es mejor?','Una objeción de precio aparece después de la demostración. ¿Cómo la atiendes?','["Confirmar qué incluye cada oferta y qué beneficio prioritario justifica la diferencia.", "Defender el precio citando especificaciones no relacionadas con su uso.", "Comparar con el equipo rival más caro de otra gama.", "Ofrecer rebaja sin revisar la política de la tienda."]'::jsonb,'Aclara la comparación y evita presiones o promesas falsas.'),
('sales-v2-camera-proof','Venta',2,'sale-demo','Una madre quiere fotos de sus hijos en movimiento. ¿Qué demostración es útil?','El cliente duda si la cámara le resolverá fotos borrosas. ¿Cómo aplicas una prueba?','["Usar un ejemplo de movimiento, mostrar el resultado y explicar límites.", "Mostrar únicamente una foto promocional de un paisaje.", "Tomar una foto en estudio con condiciones distintas.", "Repasar cifras de la cámara sin permitir una prueba."]'::jsonb,'Demuestra en condiciones representativas y explica la función.'),
('sales-v2-finance','Venta',2,'sale-objection','La cuota mensual parece cómoda, pero el cliente duda por el costo. ¿Qué aclaras?','La persona quiere pagar a plazos y pregunta si conviene. ¿Qué información debe conocer?','["Precio total, condiciones, plazo, cargos y qué acepta antes del cierre.", "Solo la mensualidad más baja, porque eso pidió.", "El precio publicitario, sin revisar cargos ni condiciones.", "La duración del contrato una vez firmado."]'::jsonb,'Una venta responsable explica condiciones completas y verificadas.'),
('sales-v2-accessory','Venta',2,'sale-close','Un cliente acepta el equipo y pregunta qué necesita adicionalmente. ¿Cómo recomiendas?','El teléfono está elegido; hay interés en accesorios. ¿Qué criterio aplicas?','["Preguntar el uso y ofrecer accesorios compatibles y necesarios, separando costos.", "Agregar el paquete más grande antes de confirmar si lo necesita.", "Decir que cualquier cargador dará exactamente la misma potencia.", "Ofrecer un accesorio por defecto sin explicar su utilidad."]'::jsonb,'La venta adicional aporta valor y exige transparencia.'),
('sales-v2-charge-claim','Competencia',2,'comp-charge','Un rival anuncia más potencia de carga en su ficha. ¿Cómo compites?','El comprador cree que la cifra de W decide toda la comparación. ¿Qué argumento es útil?','["Revisar compatibilidad, condiciones de carga y conveniencia para su rutina; reconocer el dato si es real.", "Afirmar que OPPO siempre carga más rápido sin verificar.", "Comparar solo capacidad de batería y omitir la carga.", "Desviar la conversación al color del equipo."]'::jsonb,'Diferencia especificaciones de experiencia y reconoce ventajas reales.'),
('sales-v2-software','Competencia',2,'comp-ui','El cliente utiliza una función de otra marca y teme perderla. ¿Cómo respondes?','La persona quiere comparar una función de IA del rival con ColorOS. ¿Qué haces?','["Comprobar disponibilidad en el modelo y versión de OPPO, demostrar lo equivalente y aclarar diferencias.", "Suponer que todas las funciones tienen equivalentes idénticos.", "Tomar una publicidad de una versión futura como confirmación.", "Hablar solo de la potencia del procesador."]'::jsonb,'La comparación de software requiere compatibilidad y evidencia real.'),
('sales-v2-offer-equivalence','Competencia',2,'comp-price','Dos ofertas tienen precio similar pero distinta capacidad y garantía anunciada. ¿Cómo orientas?','El usuario presenta una oferta de competencia aparentemente equivalente. ¿Qué comparas?','["Variante, garantía, accesorios incluidos, condiciones y necesidades.", "Solo el precio mostrado en letra grande.", "Únicamente la cantidad de memoria RAM.", "Los modelos de gama alta de cada fabricante."]'::jsonb,'La oferta completa y la necesidad determinan el valor.'),
('sales-v2-outdoor','Competencia',2,'comp-display','El comprador usa su móvil bajo el sol; otra marca presume mayor brillo. ¿Cómo argumentas?','Una persona trabaja al aire libre y compara pantallas. ¿Qué prueba da una comparación justa?','["Probar legibilidad en condiciones equivalentes y confirmar el tipo de brillo anunciado.", "Comparar un equipo en modo automático con el otro al mínimo.", "Elegir la pantalla de mayor tamaño como más legible.", "Prometer que cualquier pantalla se lee igual con sol directo."]'::jsonb,'Compara condiciones de uso y datos equivalentes.'),
('sales-v2-charging-habit','Tecnología',2,'tech-charge','Una persona dispone de descansos cortos para cargar. ¿Qué dato y beneficio relacionas?','Un cliente necesita recargar durante pequeñas pausas. ¿Qué debe confirmar la asesoría?','["Carga compatible, accesorios adecuados y cómo aprovechar esas pausas sin prometer tiempos universales.", "Capacidad de batería solamente.", "Que cualquier cargador de alta potencia dará el máximo del teléfono.", "Que la velocidad no cambia con temperatura ni nivel de batería."]'::jsonb,'Carga rápida aporta conveniencia, pero depende de condiciones.'),
('sales-v2-privacy','ColorOS',2,'color-privacy','El cliente presta el celular a su familia y quiere privacidad. ¿Qué haces?','El comprador quiere separar lo que otros pueden ver al usar su teléfono. ¿Cómo lo ayudas?','["Revisar opciones de privacidad compatibles y demostrar ajustes con consentimiento.", "Asegurar que todas las versiones incluyen la misma función.", "Desactivar toda seguridad para facilitar el uso compartido.", "Activar opciones sin explicar qué cambian."]'::jsonb,'Demuestra funciones compatibles, respetando consentimiento.'),
('sales-v2-silent','Venta',3,'sale-close','El cliente deja de hacer preguntas después de una prueba exitosa, pero mira el precio. ¿Cómo actúas?','La demostración resolvió la necesidad, aunque la persona se queda callada al ver las condiciones. ¿Qué cierre usas?','["Preguntar qué falta para decidir, resolver la duda y confirmar si desea avanzar.", "Dar por hecha la venta y comenzar a cobrar.", "Repetir todas las características sin preguntar por la duda.", "Cambiar a un modelo más caro para mostrar autoridad."]'::jsonb,'La señal de interés no es consentimiento; aborda la objeción y confirma.'),
('sales-v2-customer-conflict','Venta',3,'sale-needs','Una pareja compra un teléfono: uno prioriza fotos y otro trabajo. ¿Qué estrategia aplicas?','Dos usuarios compartirán un equipo y tienen prioridades diferentes. ¿Cómo construyes la recomendación?','["Identificar usos imprescindibles de ambos y probar la opción que mejor cubra su combinación.", "Elegir al que parezca dispuesto a pagar más.", "Decidir por el teléfono con la cámara más anunciada.", "Separar los argumentos sin llegar a una recomendación."]'::jsonb,'Una recomendación compartida debe reconciliar prioridades.'),
('sales-v2-return','Venta',3,'sale-objection','El comprador viene de una mala experiencia con garantía. ¿Cómo recuperas confianza?','Una persona teme que vuelva a ocurrir una falla y pregunta por soporte. ¿Cómo respondes?','["Escuchar su experiencia, explicar condiciones y canales confirmados, sin garantizar resultados fuera de política.", "Asegurar que este equipo no puede fallar.", "Minimizar lo ocurrido con la otra marca.", "Prometer una sustitución inmediata en cualquier caso."]'::jsonb,'La confianza se fortalece con empatía y condiciones reales.'),
('sales-v2-limited-stock','Venta',3,'sale-benefit','El modelo que responde mejor a la necesidad no está disponible hoy. ¿Qué haces?','Un cliente quiere comprar ahora pero la variante ideal no tiene existencia confirmada. ¿Cómo manejas el cierre?','["Explicar la disponibilidad real y ofrecer alternativa equivalente o verificar reposición.", "Prometer una fecha sin confirmarla para asegurar el pedido.", "Vender una variante con menos capacidad sin aclararlo.", "Insistir en que espere aunque otra opción sí cubra su uso."]'::jsonb,'No sacrifiques la necesidad ni transparencia por lograr el cierre.'),
('sales-v2-spec-confusion','Venta',3,'sale-objection','El cliente piensa que más RAM solucionará la falta de espacio para videos. ¿Cómo corriges?','El comprador compara RAM y memoria interna como si fueran lo mismo. ¿Qué explicación lo ayuda a decidir?','["Distinguir fluidez de multitarea y almacenamiento, y recomendar según archivos y apps.", "Elegir el número mayor, sin distinguir qué mide.", "Explicar solo la RAM extendida como solución al espacio de archivos.", "Sugerir borrar fotos antes de consultar su necesidad."]'::jsonb,'Traduce conceptos técnicos a los problemas concretos.'),
('sales-v2-comparison-close','Venta',3,'sale-close','El comprador afirma que OPPO le gustó más en la prueba y que la oferta encaja. ¿Qué haces?','La persona ya verificó su característica prioritaria y las condiciones son aceptables. ¿Cómo concretas sin presión?','["Recordar la ventaja que comprobó, confirmar su decisión y ofrecer finalizar.", "Añadir una condición de urgencia que no está confirmada.", "Volver a iniciar la demostración desde cero.", "Ofrecer descuento no autorizado para acelerar la decisión."]'::jsonb,'El cierre se basa en valor comprobado y consentimiento.'),
('sales-v2-competitor-wins','Competencia',3,'comp-evidence','La competencia supera a OPPO en una especificación verificada. El usuario la considera secundaria. ¿Qué haces?','Un rival tiene una ventaja comprobada en un aspecto que el comprador casi no usa. ¿Cómo argumentas?','["Reconocerla, comparar beneficios que sí prioriza y explicar trade-offs sin ocultar información.", "Negar la ventaja porque podría dificultar el cierre.", "Cambiar a otro segmento de precio sin justificación.", "Afirmar que todas las ventajas son irrelevantes."]'::jsonb,'Reconocer diferencias reales mejora credibilidad y pertinencia.'),
('sales-v2-portrait','Competencia',3,'comp-camera','OPPO y un rival ofrecen modos retrato. El cliente busca fotos naturales. ¿Qué comparación diseñas?','Una persona quiere retratos de familia y muestra propaganda de otra marca. ¿Qué evidencia usarías?','["Misma escena, iluminación y distancia; comparar tonos, detalle y recorte según su gusto.", "Usar fotos de internet tomadas con configuraciones desconocidas.", "Comparar un modo profesional con uno automático sin explicarlo.", "Decidir por cantidad de filtros disponibles."]'::jsonb,'Pruebas controladas ayudan a demostrar diferencias sin falsas promesas.'),
('sales-v2-network','Competencia',3,'comp-compare','Un competidor presume mejor señal; el cliente tuvo problemas en su zona. ¿Qué haces?','El usuario depende de cobertura en trabajo y casa, y compara dos equipos. ¿Cómo asesoras?','["Verificar bandas, operador y cobertura, y explicar que la experiencia depende también de la red.", "Prometer mejor cobertura en cualquier ubicación.", "Afirmar que un teléfono 5G siempre tendrá más barras.", "Comparar velocidades de pruebas hechas en redes distintas."]'::jsonb,'Una diferencia de conectividad se verifica antes de generalizar.'),
('sales-v2-update','Competencia',3,'comp-ui','El rival promete actualizaciones y el cliente compara a largo plazo. ¿Qué revisas?','Un comprador conservará su teléfono varios años. ¿Cómo comparas software y soporte?','["Política de actualizaciones confirmada para cada modelo y región, seguridad y funciones disponibles.", "La versión más nueva anunciada para cualquier gama.", "El número de funciones promocionadas sin verificar compatibilidad.", "Suponer que toda marca mantiene una política idéntica."]'::jsonb,'Compara compromiso de soporte y condiciones específicas.'),
('sales-v2-variants','Equipos',3,'eq-catalog','Dos variantes con nombres cercanos difieren en memoria y cámara. El asesor quiere recomendar una. ¿Qué hace?','El cliente muestra una ficha de otro país con el mismo nombre comercial. ¿Cómo evitas una comparación equivocada?','["Identificar SKU, región y ficha local confirmada, y explicar la diferencia relevante.", "Usar la ficha que tenga mejores cifras por ser del mismo nombre.", "Comparar únicamente el nombre de la familia.", "Asumir que todas las regiones venden las mismas variantes."]'::jsonb,'Versiones y regiones pueden cambiar especificaciones.'),
('sales-v2-durability','Tecnología',3,'tech-durability','Un cliente trabaja cerca del polvo y agua, y compara resistencia. ¿Qué exposición es responsable?','La persona usa el teléfono en exteriores. ¿Cómo demuestras valor de una protección certificada?','["Confirmar certificación y condiciones de prueba, aclarar límites de uso y garantía.", "Asegurar que ninguna caída ni líquido podrá dañarlo.", "Recomendar sumergir ambos equipos como prueba de venta.", "Comparar solo si una marca usa una palabra como resistente."]'::jsonb,'Certificación no equivale a invulnerabilidad.'),
('sales-v2-mixed-budget','Venta',4,'sale-needs','Un cliente indeciso quiere cámara, juegos, autonomía y un presupuesto fijo. ¿Qué secuencia reduce errores?','Hay varias necesidades en conflicto y el presupuesto no cambia. ¿Cómo construyes una recomendación demostrable?','["Ordenar prioridades, validar contexto, comparar dos opciones y comprobar el compromiso aceptado.", "Enumerar todas las funciones de la gama más alta antes de preguntar.", "Mostrar el equipo más barato y omitir los compromisos.", "Preguntar por color y cerrar antes de probar las principales funciones."]'::jsonb,'La venta consultiva ordena prioridades y valida compromisos.'),
('sales-v2-final-objection','Venta',4,'sale-close','El cliente acepta modelo y precio, pero no quiere perder datos. ¿Qué cierre mantiene confianza?','Una compra casi concluida se detiene por temor a migrar información. ¿Cómo resuelves y cierras?','["Explorar qué datos importan, mostrar respaldo y transferencia compatibles, aclarar límites y confirmar la compra.", "Cobrar primero y ofrecer solucionar datos después.", "Garantizar la recuperación de todas las apps sin revisar.", "Insistir en la promoción aunque ignore la objeción."]'::jsonb,'Resolver la barrera final antes de solicitar el cierre.'),
('sales-v2-hidden-objection','Venta',4,'sale-objection','El cliente repite que es caro, pero pregunta por garantía y reparación. ¿Qué haces?','Una objeción de precio podría ocultar preocupación por durabilidad. ¿Cuál es el mejor abordaje?','["Preguntar qué le preocupa realmente, explicar respaldo confirmado y comparar valor total.", "Ofrecer descuento inmediato para cerrar sin escuchar.", "Repetir únicamente las especificaciones del equipo.", "Usar la garantía como promesa de reemplazo sin revisar condiciones."]'::jsonb,'Distingue precio de confianza y resuelve la objeción real.'),
('sales-v2-decision-protocol','Venta',4,'sale-demo','El usuario confía en reseñas, pero necesita una prueba en tienda que reproduzca su uso. ¿Cómo procedes?','Una persona compara una función crítica para el trabajo, y las reseñas son contradictorias. ¿Qué haces?','["Acordar criterio, verificar condiciones, mostrar una prueba comparable y explicar límites antes de cerrar.", "Seleccionar la reseña más favorable y presentarla como definitiva.", "Usar una demostración vistosa que no reproduzca su trabajo.", "Prometer resultados futuros antes de confirmar disponibilidad."]'::jsonb,'Una demostración útil tiene criterios y condiciones claros.'),
('sales-v2-bundle','Venta',4,'sale-close','El cliente quiere comprar equipo, cargador y protección, pero su presupuesto es límite. ¿Cómo cierras?','El comprador acepta el teléfono y duda con accesorios compatibles. ¿Cómo haces una venta adicional responsable?','["Priorizar lo imprescindible, transparentar el precio conjunto y confirmar qué accesorios desea.", "Añadir todos los accesorios automáticamente para que obtenga el paquete.", "Cambiar a otro teléfono sin revisar si sigue cubriendo su necesidad.", "Ofrecer equipamiento que no es compatible para mantener el margen."]'::jsonb,'El cierre adicional debe respetar el presupuesto y consentimiento.'),
('sales-v2-claim-correction','Venta',4,'sale-trust','Durante una demostración adviertes que una función prometida no está disponible en esa variante. ¿Cómo actúas?','Un argumento de venta resultó incorrecto al comprobar la versión instalada. ¿Qué decisión protege la relación?','["Corregir el dato de inmediato, verificar alternativa compatible y dejar que el cliente decida informado.", "Mantener la promesa porque la publicidad era similar.", "Sugerir actualizar sin verificar si llegará la función.", "Cambiar de tema para evitar que cuestione el argumento."]'::jsonb,'Corregir con claridad evita una venta basada en información falsa.'),
('sales-v2-tradeoffs','Competencia',4,'comp-compare','El rival ofrece ventaja de cámara y OPPO una ventaja comprobada de carga; el cliente trabaja fuera. ¿Qué argumento es justo?','En un caso hipotético dos modelos tienen fortalezas distintas verificadas. El comprador necesita recargas rápidas. ¿Cómo comparas?','["Reconocer ambas ventajas, demostrar carga compatible y decidir según su prioridad y condiciones.", "Afirmar que OPPO gana en todos los apartados.", "Elegir el rival por una ventaja de cámara aunque sea secundaria.", "Comparar un modelo de mayor precio para ocultar diferencias."]'::jsonb,'Una comparación honesta pondera ventajas según la necesidad.'),
('sales-v2-social','Competencia',4,'comp-camera','La competencia presume video de gran resolución y OPPO confirma otra fortaleza fotográfica útil para el cliente. ¿Cómo vendes?','En dos fichas hipotéticas hay diferencias de video y fotografía; el usuario crea contenido en redes. ¿Qué haces?','["Probar el flujo real de grabar, editar y compartir, comparar resultados y explicar qué función le aporta valor.", "Prometer que uno será superior en todas las redes por una cifra.", "Elegir el de mayor resolución aunque no cumpla su flujo.", "Comparar fotos de ambos con diferente luz y encuadre."]'::jsonb,'El flujo del usuario importa más que una especificación aislada.'),
('sales-v2-comparison-total','Competencia',4,'comp-price','Un rival incluye accesorio y promoción, y OPPO posee una función validada que ahorra pasos en su trabajo. ¿Cómo diferencias?','El cliente compara ofertas distintas, pero tiene una necesidad laboral concreta. ¿Qué proceso usas?','["Revisar condiciones equivalentes, mostrar el beneficio en su tarea y explicar el valor total sin ocultar diferencias.", "Comparar únicamente el precio de lanzamiento.", "Ignorar el accesorio incluido porque favorece al rival.", "Afirmar que cualquier función vale más que la diferencia de precio."]'::jsonb,'La propuesta debe explicar valor real, costo total y condiciones.'),
('sales-v2-ecosystem','Competencia',4,'comp-ui','El usuario tiene accesorios y apps de otra marca, y busca una alternativa OPPO. ¿Cómo cierras una comparación compleja?','Una persona depende de su ecosistema actual y quiere cambiar de móvil. ¿Cómo reduces el riesgo?','["Probar compatibilidad de sus accesorios y apps, explicar qué conserva o cambia y recomendar según sus prioridades.", "Garantizar que todo accesorio y función seguirá idéntico.", "Presentar únicamente beneficios de hardware sin revisar su flujo.", "Insistir en cambiar todos sus accesorios para poder vender."]'::jsonb,'La compatibilidad y los hábitos son parte del valor del cambio.'),
('sales-v2-work-data','ColorOS',4,'color-privacy','Un comprador gestiona información laboral sensible y compara funciones de IA. ¿Qué argumento responsable das?','La persona quiere usar herramientas inteligentes con documentos de trabajo. ¿Qué confirmas antes de recomendar?','["Disponibilidad, permisos, tratamiento de información y reglas de su empresa; demostrar con datos de ejemplo.", "Usar un documento real del cliente como prueba sin pedir permiso.", "Asegurar que toda IA opera sin enviar información.", "Desactivar las opciones de privacidad para agilizar la demo."]'::jsonb,'El beneficio de software debe respetar privacidad y condiciones reales.'),
('sales-v2-signal','Tecnología',4,'tech-connect','El usuario necesita buena conectividad en distintas tiendas y quiere comparar dos modelos. ¿Cuál es una demostración válida?','El cliente atribuye a la marca cualquier fallo de red. ¿Cómo diferencias equipo, operador y entorno y orientas la venta?','["Verificar compatibilidad, probar en condiciones comparables y reconocer los límites de cobertura.", "Garantizar señal estable en todas las tiendas.", "Probar un equipo con Wi-Fi y el otro con datos móviles.", "Elegir el que muestra más barras en redes diferentes."]'::jsonb,'La evidencia comparable permite argumentar sin prometer cobertura universal.')
on conflict(key) do nothing;

-- Keep the original variants function unchanged for history and offline telemetry validation.
create or replace function academy_question_private.arena_sales_variants(p_channel text,p_tier integer)
returns table(bank_key text,topic text,subtopic text,difficulty integer,question text,options jsonb,correct integer,hint text,feedback text)
language sql stable set search_path=pg_catalog as $$
 select v.* from academy_question_private.variants(p_channel,p_tier) v
 where p_channel in ('practice','competitive') and p_tier between 1 and 4
 and v.bank_key not like '%:calc:%' and v.bank_key not like '%:catalog%'
$$;
revoke all on function academy_question_private.arena_sales_variants(text,integer) from public,anon,authenticated;
CREATE OR REPLACE FUNCTION academy_arena_private.bootstrap()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if not academy_arena_online.allowed() then raise exception 'Acceso no autorizado' using errcode='42501'; end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('id',v.bank_key,'tier',v.difficulty,'category',v.topic,'q',v.question,'opts',v.options,'answer',v.correct) order by v.bank_key),'[]'::jsonb)
 from generate_series(1,4) t(n) cross join lateral academy_question_private.arena_sales_variants('practice',t.n) v);
end $function$
;
CREATE OR REPLACE FUNCTION academy_arena_online.next_question(s jsonb, p_tier integer, p_previous text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare selected record; options_shuffled jsonb; correct_index integer; players uuid[];
begin
 if p_tier not between 1 and 4 then return null; end if;
 select coalesce(array_agg(value::uuid) filter(where value is not null),'{}'::uuid[]) into players
 from jsonb_array_elements_text(coalesce(s->'question_players','[]'::jsonb)) x(value);
 with current_raw as materialized (
  select h.e->>'id' id,h.e->>'hash' hash,h.ord from jsonb_array_elements(coalesce(s->'question_history','[]'::jsonb)) with ordinality h(e,ord)
 ), previous_rooms as materialized (
  select distinct r.id,r.updated_at,r.state
  from unnest(players) p(uid)
  cross join lateral (
   select z.id,z.updated_at,z.state from academy_arena_online.rooms z
   where (z.p1=p.uid or z.p2=p.uid) and z.id::text is distinct from s->>'question_room'
    and z.updated_at>=now()-interval '60 days'
    and jsonb_typeof(z.state->'question_history')='array'
    and jsonb_array_length(z.state->'question_history')>0
   order by z.updated_at desc,z.id limit 20
  ) r
 ), prior_raw as materialized (
  select h.e->>'id' id,h.e->>'hash' hash,r.updated_at,h.ord
  from previous_rooms r cross join lateral jsonb_array_elements(r.state->'question_history') with ordinality h(e,ord)
 ), current_hash as (select hash,max(ord) last_ord from current_raw group by hash),
 current_id as (select id,max(ord) last_ord from current_raw group by id),
 prior_hash as (select hash,max(updated_at) last_seen from prior_raw group by hash),
 prior_id as (select id,max(updated_at) last_seen from prior_raw group by id),
 families as materialized (
  select distinct academy_question_private.arena_family(id) family from (
   (select id from current_raw order by ord desc limit 40)
   union all
   (select id from prior_raw order by updated_at desc,ord desc limit 80)
  ) r
 ), bank as materialized (
  select v.*,md5(v.question) qhash,academy_question_private.arena_family(v.bank_key) family
  from academy_question_private.arena_sales_variants('competitive',p_tier) v
  where v.question is not null and jsonb_array_length(v.options)=4
 ), unique_texts as materialized (
  select distinct on (v.qhash) v.*,
   greatest(ch.last_ord,ci.last_ord) current_ord,
   greatest(ph.last_seen,pi.last_seen) past_at,
   case when v.bank_key=p_previous then 1 else 0 end immediate,
   case when f.family is not null then 1 else 0 end family_recent
  from bank v
  left join current_hash ch on ch.hash=v.qhash left join current_id ci on ci.id=v.bank_key
  left join prior_hash ph on ph.hash=v.qhash left join prior_id pi on pi.id=v.bank_key
  left join families f on f.family=v.family
  order by v.qhash,case when v.bank_key=p_previous then 1 else 0 end,
   greatest(ch.last_ord,ci.last_ord) nulls first,greatest(ph.last_seen,pi.last_seen) nulls first,random()
 )
 select v.* into selected from unique_texts v order by
  (v.current_ord is not null)::integer, v.immediate,
  (v.past_at is not null)::integer,
  v.current_ord nulls first,v.past_at nulls first,
  v.family_recent,
  -ln(greatest(random(),0.000001))*count(*) over(partition by v.topic) /
    (case v.topic when 'Venta' then 45.0 when 'Competencia' then 35.0 when 'Equipos' then 8.0 when 'Tecnología' then 7.0 else 5.0 end)
    * case when v.bank_key like '%:applied:%' then 0.65 else 1.0 end
 limit 1;
 if not found then return null; end if;
 select jsonb_agg(a.val order by a.pos),max(a.pos-1) filter(where a.ord=selected.correct+1)
 into options_shuffled,correct_index
 from (select e.val,e.ord,row_number() over(order by random()) pos from jsonb_array_elements(selected.options) with ordinality e(val,ord)) a;
 return jsonb_build_object('id',selected.bank_key,'category',selected.topic,'q',selected.question,'opts',options_shuffled,'answer',correct_index,'token',gen_random_uuid());
end $function$
;
-- Count resolved actions as before, but preserve the active player's turn and its deadline after success.
create or replace function academy_arena_online.async_resolve_action(s jsonb,m jsonb,actor integer,next_side integer,t bigint)
returns jsonb language plpgsql set search_path=pg_catalog as $$
declare n int:=coalesce((s->>'turn_count')::int,0)+1; a numeric;b numeric;q jsonb;
begin
 s:=s||jsonb_build_object('turn_count',n);
 if s->'winner'<>'null'::jsonb then return s; end if;
 if s->>'mode'='territory' and n>=20 then
  a:=academy_arena_online.area(s,m,0); b:=academy_arena_online.area(s,m,1);
  if a<>b then return academy_arena_online.finish_mode(s,case when a>b then 0 else 1 end,'async_turn_limit'); end if;
  q:=academy_arena_online.next_question(s,3);
  if q is null then raise exception 'Banco incompleto'; end if;
  s:=academy_arena_online.remember_question(s,q);
  s:=academy_arena_online.event(s,jsonb_build_object('type','sudden_death','i',-1));
  s:=s||jsonb_build_object('sudden_death',true,'duel',jsonb_build_object('i',-1,'attacker',next_side,'defender',1-next_side,'need',1,'round',1,'score','[0,0]'::jsonb,'q',q,'answers','[null,null]'::jsonb,'start',null,'deadline',null,'phase','await_open','sudden',true,'streak',true));
 end if;
 if next_side=actor then return s; end if;
 return academy_arena_online.async_switch(s,next_side,t);
end $$;
revoke all on function academy_arena_online.async_resolve_action(jsonb,jsonb,integer,integer,bigint) from public,anon,authenticated;
create or replace function academy_arena_online.async_finish_turn(s jsonb,m jsonb,actor integer,t bigint)
returns jsonb language sql set search_path=pg_catalog as $$ select academy_arena_online.async_resolve_action(s,m,actor,1-actor,t) $$;

-- A contested territory is a race to the required number of correct answers:
-- one distinct question per play; a correct answer retains initiative, a miss/timeout passes it.
-- If an old paired round is already half-answered, settle that round once before using the new rules.
create or replace function academy_arena_online.async_duel_answer(s jsonb,m jsonb,side integer,choice integer,t bigint)
returns jsonb language plpgsql set search_path=pg_catalog as $$
declare d jsonb:=s->'duel';q jsonb:=d->'q';other int:=1-side;atk int:=(d->>'attacker')::int;def int:=(d->>'defender')::int;i int:=(d->>'i')::int;
 oldpair boolean:=not coalesce((d->>'streak')::boolean,false) and coalesce(d->'answers'->other,'null'::jsonb)<>'null'::jsonb;
 ok boolean:=coalesce(choice=(q->>'answer')::int,false);other_ok boolean;point_side int:=-1;winner_side int:=-1;next_side int;score jsonb:=d->'score';
 round_n int:=(d->>'round')::int;need int:=(d->>'need')::int;nextq jsonb;elapsed bigint;
begin
 if q is null or q='null'::jsonb or d->>'phase'<>'question' or side<>(s->>'turn')::int or d->'answers'->side<>'null'::jsonb then return s; end if;
 s:=academy_arena_online.record_answer(s,side,ok,q->>'category');
 s:=academy_arena_online.record_error(s,side,ok,q,choice);
 next_side:=case when ok then side else other end;
 if oldpair then
  other_ok:=coalesce((d->'answers'->other->>'choice')::int=(q->>'answer')::int,false);
  elapsed:=case when choice is null then 15000 else greatest(0,t-(d->>'start')::bigint) end;
  if ok and not other_ok then point_side:=side;
  elsif other_ok and not ok then point_side:=other;
  elsif ok and other_ok and abs(elapsed-(d->'answers'->other->>'elapsed')::bigint)>=100 then point_side:=case when elapsed<(d->'answers'->other->>'elapsed')::bigint then side else other end;
  end if;
 else
  if ok then point_side:=side;end if;
 end if;
 if point_side>=0 then score:=jsonb_set(score,array[point_side::text],to_jsonb((score->>point_side)::int+1));end if;
 s:=academy_arena_online.event(s,jsonb_build_object('type','duel_round','i',i,'attacker',atk,'round',round_n,'winner',point_side));
 s:=jsonb_set(s,array['messages',side::text],to_jsonb(case when ok then '¡Correcto! Conservas la iniciativa.' else 'Incorrecto. Respuesta: '||(q->'opts'->>((q->>'answer')::int))||'. Turno del rival.' end));
 if coalesce((d->>'sudden')::boolean,false) then
  if point_side>=0 then return academy_arena_online.finish_mode(s,point_side,'sudden_death');end if;
  if round_n>=6 then return academy_arena_online.finish_mode(s,-1,'sudden_death');end if;
 elsif (score->>atk)::int>=need or (score->>def)::int>=need then
  winner_side:=case when (score->>atk)::int>=need then atk else def end;
  s:=academy_arena_online.event(s,jsonb_build_object('type','duel_result','i',i,'winner',winner_side));
  if winner_side=atk then s:=academy_arena_online.capture(s,m,i,atk);end if;
  s:=s||jsonb_build_object('duel',null);
  s:=jsonb_set(s,array['messages',winner_side::text],to_jsonb(case when winner_side=atk then '¡Disputa ganada! Conquistaste el territorio y conservas el turno.' else '¡Defendiste el territorio! Conservas el turno.' end));
  s:=jsonb_set(s,array['messages',(1-winner_side)::text],to_jsonb('Disputa resuelta: el rival conserva la iniciativa.'));
  return academy_arena_online.async_resolve_action(s,m,side,winner_side,t);
 end if;
 nextq:=academy_arena_online.next_question(s,case when i<0 then 3 else (m->i->>'questions')::int end,q->>'id');
 if nextq is null then raise exception 'Banco incompleto';end if;
 s:=academy_arena_online.remember_question(s,nextq);
 s:=jsonb_set(s,'{duel}',d||jsonb_build_object('round',round_n+1,'score',score,'q',nextq,'answers','[null,null]'::jsonb,'phase','await_open','start',null,'deadline',null,'streak',true));
 if next_side=side then return s;end if;
 return academy_arena_online.async_switch(s,next_side,t);
end $$;
CREATE OR REPLACE FUNCTION academy_arena_online.async_action(s jsonb, m jsonb, side integer, action text, args jsonb, t bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE a jsonb:=s->'attempts'->side; d jsonb:=s->'duel'; q jsonb; i int; choice int; cnt int; ok boolean;
BEGIN
 IF s->'winner'<>'null'::jsonb OR coalesce((s->>'async_cancelled')::boolean,false) OR side<0 OR action='state' THEN RETURN s; END IF;
 IF action='quit' THEN
  IF coalesce((s->'stats'->(1-side)->>'total')::int,0)>0 THEN RETURN academy_arena_online.finish_mode(s,1-side,'abandoned'); END IF;
  RETURN s||jsonb_build_object('async_cancelled',true,'reason','unplayed','attempts','[null,null]'::jsonb,'duel',null);
 END IF;
 IF side<>(s->>'turn')::int THEN RETURN s; END IF;
 IF action='target' AND d='null'::jsonb AND a='null'::jsonb THEN
  i:=(args->>'target')::int;
  IF i IS NULL OR i<0 OR i>=jsonb_array_length(m) OR NOT academy_arena_online.adj(s,m,i,side) OR (s->'owners'->>i)::int=side THEN RAISE EXCEPTION 'Territorio no disponible'; END IF;
  IF (s->'owners'->>i)::int=1-side THEN
   s:=academy_arena_online.duel(s,m,i,side,t);
   RETURN jsonb_set(s,'{duel}',(s->'duel')||jsonb_build_object('phase','await_open','start',null,'deadline',null,'streak',true));
  END IF;
  q:=academy_arena_online.next_question(s,(m->i->>'questions')::int); IF q IS NULL THEN RAISE EXCEPTION 'Banco incompleto'; END IF;
  s:=academy_arena_online.remember_question(s,q);
  RETURN jsonb_set(s,array['attempts',side::text],jsonb_build_object('i',i,'done',0,'need',(m->i->>'questions')::int,'q',q));
 ELSIF action='open_question' AND d->>'phase'='await_open' AND d->'answers'->side='null'::jsonb THEN
  RETURN jsonb_set(s,'{duel}',d||jsonb_build_object('phase','question','start',t,'deadline',least(t+15000,(s->>'turn_deadline')::bigint)));
 ELSIF action='cancel' AND d='null'::jsonb AND a<>'null'::jsonb THEN
  RETURN academy_arena_online.async_finish_turn(jsonb_set(s,array['attempts',side::text],'null'),m,side,t);
 ELSIF action='answer' THEN
  choice:=(args->>'choice')::int;
  IF d->>'phase'='question' AND d->'q'->>'token'=args->>'token' AND d->'answers'->side='null'::jsonb AND t<(d->>'deadline')::bigint AND choice>=0 AND choice<jsonb_array_length(d->'q'->'opts') THEN
   RETURN academy_arena_online.async_duel_answer(s,m,side,choice,t);
  ELSIF d='null'::jsonb AND a<>'null'::jsonb AND a->'q'->>'token'=args->>'token' AND choice>=0 AND choice<jsonb_array_length(a->'q'->'opts') THEN
   i:=(a->>'i')::int; ok:=choice=(a->'q'->>'answer')::int; cnt:=(a->>'done')::int+1;
   s:=academy_arena_online.record_answer(s,side,ok,a->'q'->>'category');
   s:=academy_arena_online.record_error(s,side,ok,a->'q',choice);
   IF NOT ok OR cnt>=(a->>'need')::int THEN
    s:=jsonb_set(s,array['attempts',side::text],'null');
    IF ok THEN
     s:=academy_arena_online.capture(s,m,i,side);
     s:=jsonb_set(s,array['messages',side::text],to_jsonb('¡Conquistaste '||(m->i->>'name')||'! Respuesta correcta: conservas el turno.'));
    ELSE s:=jsonb_set(s,array['messages',side::text],to_jsonb('Incorrecto: '||(a->'q'->'opts'->>((a->'q'->>'answer')::int)))); END IF;
    RETURN academy_arena_online.async_resolve_action(s,m,side,case when ok then side else 1-side end,t);
   END IF;
   q:=academy_arena_online.next_question(s,(m->i->>'questions')::int,a->'q'->>'id'); IF q IS NULL THEN RAISE EXCEPTION 'Banco incompleto'; END IF;
   s:=academy_arena_online.remember_question(s,q);
   RETURN jsonb_set(jsonb_set(s,array['messages',side::text],to_jsonb('¡Correcto! Continúas conquistando.')),array['attempts',side::text],a||jsonb_build_object('done',cnt,'q',q));
  END IF;
 END IF;
 RETURN s;
END $function$
;

