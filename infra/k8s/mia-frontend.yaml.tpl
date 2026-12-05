apiVersion: apps/v1
kind: Deployment
metadata:
  name: mia-frontend
  namespace: mia
  labels:
    app: mia-frontend
spec:
  replicas: 1
  selector:
    matchLabels:
      app: mia-frontend
  template:
    metadata:
      labels:
        app: mia-frontend
    spec:
      containers:
        - name: mia-frontend
          image: __ARTIFACT_REGISTRY_URL__/mia-frontend:__IMAGE_TAG__
          imagePullPolicy: Always
          ports:
            - containerPort: 80
          env:
            - name: BACKEND_UPSTREAM
              value: "http://mia-backend.mia.svc.cluster.local:8080"
          resources:
            requests:
              cpu: 50m
              memory: 64Mi
            limits:
              cpu: 200m
              memory: 192Mi
          readinessProbe:
            httpGet:
              path: /
              port: 80
            initialDelaySeconds: 3
            periodSeconds: 5
          livenessProbe:
            httpGet:
              path: /
              port: 80
            initialDelaySeconds: 10
            periodSeconds: 15
---
apiVersion: v1
kind: Service
metadata:
  name: mia-frontend
  namespace: mia
  labels:
    app: mia-frontend
  annotations:
    cloud.google.com/backend-config: '{"default": "mia-frontend-config"}'
    cloud.google.com/neg: '{"ingress": true}'
spec:
  type: ClusterIP
  selector:
    app: mia-frontend
  ports:
    - name: http
      port: 80
      targetPort: 80
