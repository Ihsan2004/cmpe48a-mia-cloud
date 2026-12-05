apiVersion: apps/v1
kind: Deployment
metadata:
  name: mia-backend
  namespace: mia
  labels:
    app: mia-backend
spec:
  replicas: 1
  selector:
    matchLabels:
      app: mia-backend
  template:
    metadata:
      labels:
        app: mia-backend
    spec:
      containers:
        - name: mia-backend
          image: __ARTIFACT_REGISTRY_URL__/mia-backend:__IMAGE_TAG__
          imagePullPolicy: Always
          ports:
            - containerPort: 8080
          envFrom:
            - configMapRef:
                name: mia-config
            - secretRef:
                name: mia-secrets
          resources:
            requests:
              cpu: 100m
              memory: 128Mi
            limits:
              cpu: 400m
              memory: 512Mi
          readinessProbe:
            httpGet:
              path: /health
              port: 8080
            initialDelaySeconds: 5
            periodSeconds: 5
          livenessProbe:
            httpGet:
              path: /health
              port: 8080
            initialDelaySeconds: 15
            periodSeconds: 15
---
apiVersion: v1
kind: Service
metadata:
  name: mia-backend
  namespace: mia
  labels:
    app: mia-backend
  annotations:
    cloud.google.com/backend-config: '{"default": "mia-backend-config"}'
    cloud.google.com/neg: '{"ingress": true}'
spec:
  type: ClusterIP
  selector:
    app: mia-backend
  ports:
    - name: http
      port: 8080
      targetPort: 8080
---
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: mia-backend-hpa
  namespace: mia
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: mia-backend
  minReplicas: 1
  maxReplicas: 5
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 50
  behavior:
    scaleUp:
      stabilizationWindowSeconds: 15
      policies:
        - type: Pods
          value: 2
          periodSeconds: 30
    scaleDown:
      stabilizationWindowSeconds: 120
